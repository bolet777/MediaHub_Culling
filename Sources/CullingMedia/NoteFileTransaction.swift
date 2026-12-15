import CullingCore
import Foundation

/// Transaction prudente d'écriture de note (slice 069) : sauvegarde hors du dossier de la photo, journal,
/// relecture avant remplacement, remplacement par un temporaire voisin, relectures, constat, restauration.
/// Elle reçoit des octets déjà préparés et ne connaît aucun format.
enum NoteFileTransaction {
    /// Après la préparation : sauvegarde, journal, remplacement et conclusion.
    /// `constater` reçoit les octets relus après remplacement. Il est appelé une seule fois.
    static func executer(
        au url: URL,
        original data: Data,
        nouveau: Data,
        format: FormatEcriture,
        sauvegardeDans dossier: URL,
        journal: ((URL, Data) throws -> Void)?,
        noterTemporaire: ((URL) throws -> Void)?,
        injection: InjectionEcriture,
        constater: (Data) -> ConstatPreservation
    ) -> BilanEcriture {
        let sauvegardeURL = dossier.appendingPathComponent("\(UUID().uuidString).octets")
        do {
            try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            try data.write(to: sauvegardeURL, options: .atomic)
        } catch {
            return bilan(etat: .echec(.access), format: format, constats: .nonVerifies)
        }
        let sauvegarde = SauvegardeEcriture(emplacement: sauvegardeURL, restaurable: false)
        if let journal {
            do {
                try journal(sauvegardeURL, nouveau)
            } catch {
                try? FileManager.default.removeItem(at: sauvegardeURL)
                return bilan(etat: .echec(.access), format: format, constats: .nonVerifies)
            }
        }
        if injection == .avantRemplacement {
            return bilan(etat: .echec(.interrupted), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
        }
        if case let .pendantPreparation(intrus) = injection {
            try? intrus.write(to: url, options: .atomic)
        }
        switch lireOctets(url) {
        case .illisible:
            return bilan(etat: .echec(.unreadable), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
        case let .octets(relu):
            guard relu == data else {
                return bilan(etat: .echec(.externalChange), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
            }
        }

        let remplace = remplacer(url, par: nouveau, noter: noterTemporaire)
        guard remplace == nil else {
            return bilan(
                etat: .echec(remplace?.reason ?? .unreadable), format: format, constats: .nonVerifies,
                sauvegarde: sauvegarde, diagnostic: remplace?.detail
            )
        }
        if injection == .apresRemplacement {
            let refus = restaurerAutomatique(url, depuis: sauvegardeURL, attendus: nouveau)
            return bilan(
                etat: .echec(refus ?? .interrupted), format: format, constats: .nonVerifies, sauvegarde: sauvegarde
            )
        }
        if case let .remplacementExterne(intrus) = injection {
            _ = remplacer(url, par: intrus)
        }
        if injection == .lectureImpossible {
            try? FileManager.default.removeItem(at: url)
        }

        guard case let .octets(ecrit) = lireOctets(url) else {
            return bilan(etat: .echec(.unreadable), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
        }
        guard ecrit == nouveau else {
            return bilan(etat: .echec(.externalChange), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
        }
        if case let .pendantRelecture(intrus) = injection {
            try? intrus.write(to: url, options: .atomic)
        }
        let constats = constater(ecrit)
        switch lireOctets(url) {
        case .illisible:
            return bilan(etat: .echec(.unreadable), format: format, constats: constats, sauvegarde: sauvegarde)
        case let .octets(confirmation):
            guard confirmation == ecrit else {
                return bilan(etat: .echec(.externalChange), format: format, constats: constats, sauvegarde: sauvegarde)
            }
            if constats.autorisentVerification {
                var conservee = sauvegarde
                conservee.restaurable = true
                var verifie = bilan(
                    etat: EtatEcriture(kind: .verified, failureReason: nil),
                    format: format, constats: constats, sauvegarde: conservee
                )
                verifie.confirmes = OctetsConfirmes(original: data, ecrit: confirmation)
                return verifie
            }
            let refus = restaurerAutomatique(url, depuis: sauvegardeURL, attendus: ecrit)
            return bilan(
                etat: .echec(refus ?? .preservation), format: format, constats: constats, sauvegarde: sauvegarde
            )
        }
    }

    /// Remet les octets sauvegardés si le fichier est encore celui qui a été écrit.
    static func restaurer(
        au url: URL, sauvegarde: SauvegardeEcriture, octetsAttendus: Data,
        noterTemporaire: ((URL) throws -> Void)?
    ) -> EtatEcriture {
        guard sauvegarde.restaurable,
              let backup = try? Data(contentsOf: sauvegarde.emplacement),
              let actuel = try? Data(contentsOf: url),
              actuel == octetsAttendus
        else { return .echec(.externalChange) }
        guard remettre(url, depuis: sauvegarde.emplacement, noter: noterTemporaire) == nil else { return .echec(.access) }
        guard (try? Data(contentsOf: url)) == backup else { return .echec(.access) }
        return EtatEcriture(kind: .local, failureReason: nil)
    }

    static func sauvegardeHorsPhoto(_ dossier: URL, photo: URL) -> Bool {
        let photoDir = photo.deletingLastPathComponent().standardizedFileURL.path
        let backup = dossier.standardizedFileURL.path
        return backup != photoDir && !backup.hasPrefix(photoDir + "/")
    }

    private struct RemplacementEchec {
        var reason: EcritureFailure
        var detail: String
    }

    private static func remplacer(_ url: URL, par data: Data, noter: ((URL) throws -> Void)? = nil) -> RemplacementEchec? {
        let temporaire = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).culling-tmp")
        do {
            if let noter { try noter(temporaire) }
            try data.write(to: temporaire, options: .atomic)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temporaire)
            return nil
        } catch {
            if FileManager.default.fileExists(atPath: temporaire.path) {
                try? FileManager.default.removeItem(at: temporaire)
            }
            let classe = EcritureDiagnostic.classify(error)
            return RemplacementEchec(reason: classe.reason, detail: classe.detail)
        }
    }

    /// Restaure seulement si une lecture fraîche retrouve exactement `attendus`.
    /// Une lecture impossible ne réécrit rien.
    private static func restaurerAutomatique(_ url: URL, depuis sauvegarde: URL, attendus: Data) -> EcritureFailure? {
        guard let backup = try? Data(contentsOf: sauvegarde) else { return .access }
        guard let actuel = try? Data(contentsOf: url) else { return .unreadable }
        guard actuel == attendus else { return .externalChange }
        guard remplacer(url, par: backup) == nil else { return .access }
        guard (try? Data(contentsOf: url)) == backup else { return .access }
        return nil
    }

    private enum LectureOctets {
        case octets(Data)
        case illisible
    }

    private static func lireOctets(_ url: URL) -> LectureOctets {
        guard let data = try? Data(contentsOf: url) else { return .illisible }
        return .octets(data)
    }

    @discardableResult
    private static func remettre(_ url: URL, depuis sauvegarde: URL, noter: ((URL) throws -> Void)? = nil) -> EcritureFailure? {
        guard let data = try? Data(contentsOf: sauvegarde) else { return .access }
        return remplacer(url, par: data, noter: noter)?.reason
    }
}
