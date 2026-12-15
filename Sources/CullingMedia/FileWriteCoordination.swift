import CullingCore
import CryptoKit
import Foundation

/// Sauvegarde hors du dossier de photos. Les essais passent un dossier temporaire.
public enum FileWriteBackup {
    public static func directory(override: URL? = nil) -> URL {
        if let override { return override }
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("MediaHubCulling/write-backups", isDirectory: true)
    }
}

/// Une écriture, une restauration, une découverte et une indexation ne se croisent pas.
/// Le verrou reste pris pendant tout le travail, y compris ses attentes.
/// Le détenteur ne doit pas attendre une autre de ces activités : elle prend le même verrou.
public actor FileActivitySerializer {
    public static let shared = FileActivitySerializer()

    public init() {}
    private var locked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public func run<T: Sendable>(_ operation: () async throws -> T) async rethrows -> T {
        await acquire()
        do {
            let value = try await operation()
            release()
            return value
        } catch {
            release()
            throw error
        }
    }

    private func acquire() async {
        if !locked {
            locked = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func release() {
        if waiters.isEmpty {
            locked = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}

/// Coupure d'essai d'une restauration, après le journal et avant l'adoption.
public enum RestaurationInjection: Equatable, Sendable {
    case aucune
    /// Le journal `restore` est posé. Le fichier n'a pas encore été remplacé.
    case apresJournal
    /// Les octets de la sauvegarde sont en place. L'adoption n'a pas eu lieu.
    case apresRemplacement
}

/// Relie le remplacement du JPEG au catalogue. Une reprise ne conclut pas
/// `verified` sur le seul condensat : elle rejoue la note et la préservation
/// avec la sauvegarde. Elle ne réécrit pas un état qu'elle ne peut pas relire.
public enum FileWriteCoordination {
    public static func ecrireUnePhoto(
        catalog: Catalog,
        assetID: Int64,
        url: URL,
        valeur: ValeurEcrite,
        backups: URL,
        empreinte: EmpreinteFichier,
        observer: any FileObserving,
        root: URL,
        at date: Date = Date()
    ) throws -> EtatEcriture {
        let started = Started()
        let bilan = RatingFileWrite.ecrire(
            au: url, valeur: valeur, sauvegardeDans: backups, empreinte: empreinte,
            relecture: RatingFileWrite.relectureApplication
        ) { backupURL, nouveau in
            try catalog.recordFileWrite(
                assetID: assetID, kind: .pending, failure: nil,
                stars: valeur.etoiles, requestedClear: valeur.etoiles == nil,
                backupName: backupURL.lastPathComponent,
                writtenSHA256: FileWriteHash.hex(nouveau), contentSHA256: nil,
                adoption: nil, imageToken: nil, at: date
            )
            started.flag = true
        } noterTemporaire: { temporaire in
            try catalog.noteFileWriteTemporary(assetID: assetID, name: temporaire.lastPathComponent)
        }
        if !started.flag {
            try catalog.recordFileWrite(
                assetID: assetID, kind: .failed, failure: raisonFichier(bilan.etat.failureReason),
                stars: valeur.etoiles, requestedClear: valeur.etoiles == nil,
                backupName: nil, writtenSHA256: nil, contentSHA256: nil,
                adoption: nil, imageToken: nil, at: date
            )
            var etat = bilan.etat
            etat.diagnostic = bilan.diagnostic
            return etat
        }
        try conclure(
            catalog: catalog, assetID: assetID, url: url, valeur: valeur,
            bilan: bilan, observer: observer, root: root, at: date
        )
        guard let library = try libraryID(catalog, assetID: assetID) else {
            var etat = bilan.etat
            etat.diagnostic = bilan.diagnostic
            return etat
        }
        var rendu = (try catalog.fileWrites(inLibrary: library))[assetID].map { etat(de: $0) } ?? bilan.etat
        rendu.diagnostic = bilan.diagnostic
        return rendu
    }

    public static func restaurerUnePhoto(
        catalog: Catalog,
        assetID: Int64,
        url: URL,
        backups: URL,
        observer: any FileObserving,
        root: URL,
        at date: Date = Date(),
        injection: RestaurationInjection = .aucune
    ) throws -> EtatEcriture {
        guard let library = try libraryID(catalog, assetID: assetID),
              let record = try catalog.fileWrites(inLibrary: library)[assetID],
              record.kind == .verified,
              let backupName = record.backupName,
              let written = record.writtenSHA256,
              let actuel = try? Data(contentsOf: url)
        else {
            return .echec(.access)
        }
        let backupURL = backups.appendingPathComponent(backupName)
        guard let sauvegarde = try? Data(contentsOf: backupURL) else { return .echec(.access) }
        let decision = FileWriteResume.decide(
            fileSHA: FileWriteHash.hex(actuel), writtenSHA: written, backupSHA: FileWriteHash.hex(sauvegarde)
        )
        guard decision == .octetsPrepares else {
            try catalog.recordFileWrite(
                assetID: assetID, kind: .failed, failure: .externalChange,
                stars: record.stars, requestedClear: record.requestedClear,
                backupName: backupName, writtenSHA256: written,
                contentSHA256: FileWriteHash.hex(actuel),
                adoption: nil, imageToken: nil, intent: .write, at: date
            )
            return .echec(.externalChange)
        }
        guard let confirme = try? Data(contentsOf: url), confirme == actuel else {
            return .echec(.externalChange)
        }
        try catalog.recordFileWrite(
            assetID: assetID, kind: .pending, failure: nil,
            stars: record.stars, requestedClear: record.requestedClear,
            backupName: backupName, writtenSHA256: written,
            contentSHA256: FileWriteHash.hex(sauvegarde),
            adoption: nil, imageToken: nil, intent: .restore, at: date
        )
        if injection == .apresJournal { return .echec(.interrupted) }
        let etat = RatingFileWrite.restaurer(
            au: url,
            sauvegarde: SauvegardeEcriture(emplacement: backupURL, restaurable: true),
            octetsAttendus: confirme
        ) { temporaire in
            try catalog.noteFileWriteTemporary(assetID: assetID, name: temporaire.lastPathComponent)
        }
        if injection == .apresRemplacement { return .echec(.interrupted) }
        guard etat.kind == .local, let remis = try? Data(contentsOf: url), remis == sauvegarde else {
            try catalog.recordFileWrite(
                assetID: assetID, kind: .failed, failure: raisonFichier(etat.failureReason ?? .externalChange),
                stars: record.stars, requestedClear: record.requestedClear,
                backupName: backupName, writtenSHA256: written, contentSHA256: nil,
                adoption: nil, imageToken: nil, intent: .write, at: date
            )
            return etat.kind == .local ? .echec(.access) : etat
        }
        try adopterRestauration(
            catalog: catalog, record: record, url: url, remis: remis,
            backupName: backupName, written: written, observer: observer, root: root, at: date
        )
        return etat
    }

    /// Avant une découverte : termine les écritures interrompues sans écraser une modification externe.
    @discardableResult
    public static func reprendre(
        catalog: Catalog,
        libraryID: Int64,
        root: URL,
        backups: URL,
        observer: any FileObserving,
        at date: Date = Date()
    ) throws -> Int {
        let pending = try catalog.pendingFileWrites(inLibrary: libraryID)
        for record in pending {
            guard let photo = try catalog.photo(id: record.assetID) else { continue }
            let url = root.appendingPathComponent(photo.relativePath)
            retirerTemporaireJournalise(record.tempName, dans: url.deletingLastPathComponent())
            guard let backupName = record.backupName, let written = record.writtenSHA256,
                  let sauvegarde = try? Data(contentsOf: backups.appendingPathComponent(backupName))
            else {
                try marquer(catalog, record: record, failure: .interrupted, content: nil, adoption: nil, token: nil, at: date)
                continue
            }
            guard let actuel = try? Data(contentsOf: url) else {
                try marquer(catalog, record: record, failure: .unreadable, content: nil, adoption: nil, token: nil, at: date)
                continue
            }
            let decision = FileWriteResume.decide(
                fileSHA: FileWriteHash.hex(actuel), writtenSHA: written,
                backupSHA: FileWriteHash.hex(sauvegarde)
            )
            if record.intent == .restore {
                try reprendreRestauration(
                    catalog: catalog, record: record, url: url, actuel: actuel,
                    sauvegarde: sauvegarde, backupName: backupName, written: written,
                    observer: observer, root: root, at: date
                )
                continue
            }
            switch decision {
            case .octetsPrepares:
                try verifierPreparation(
                    catalog: catalog, record: record, url: url, actuel: actuel,
                    sauvegarde: sauvegarde, backupName: backupName, written: written,
                    backups: backups, observer: observer, root: root, at: date
                )
            case .interrupted:
                try catalog.recordFileWrite(
                    assetID: record.assetID, kind: .failed, failure: .interrupted,
                    stars: record.stars, requestedClear: record.requestedClear,
                    backupName: backupName, writtenSHA256: written,
                    contentSHA256: FileWriteHash.hex(actuel),
                    adoption: adoption(url: url, observer: observer, root: root, at: date),
                    imageToken: nil, at: date
                )
            case .externalConflict:
                try catalog.recordFileWrite(
                    assetID: record.assetID, kind: .failed, failure: .externalChange,
                    stars: record.stars, requestedClear: record.requestedClear,
                    backupName: backupName, writtenSHA256: written,
                    contentSHA256: FileWriteHash.hex(actuel),
                    adoption: nil, imageToken: nil, at: date
                )
            }
        }
        return pending.count
    }

    /// Slice 073 : une écriture vérifiée se conclut sur les octets confirmés par la transaction, sans relire
    /// le fichier ni la sauvegarde.
    private static func conclure(
        catalog: Catalog, assetID: Int64, url: URL, valeur: ValeurEcrite,
        bilan: BilanEcriture, observer: any FileObserving, root: URL, at date: Date
    ) throws {
        guard let library = try libraryID(catalog, assetID: assetID),
              let record = try catalog.fileWrites(inLibrary: library)[assetID],
              let backupName = record.backupName, let written = record.writtenSHA256
        else { return }
        let backupURL = recordBackup(backupsOf: bilan, fallbackName: backupName)
        let actuel: Data
        let decision: FileWriteResume.Decision
        let contenu: String
        if let confirmes = bilan.confirmes {
            actuel = confirmes.ecrit
            decision = .octetsPrepares
            contenu = written
        } else {
            guard let lu = try? Data(contentsOf: url), let sauvegarde = try? Data(contentsOf: backupURL) else { return }
            actuel = lu
            decision = FileWriteResume.decide(
                fileSHA: FileWriteHash.hex(lu), writtenSHA: written, backupSHA: FileWriteHash.hex(sauvegarde)
            )
            contenu = FileWriteHash.hex(lu)
        }
        let decided = conclusion(
            writerVerified: bilan.etat.kind == .verified,
            resume: decision,
            reread: RatingFileWrite.noteDesOctets(actuel),
            requested: valeur,
            writerFailure: bilan.etat.failureReason
        )
        let adopte = decision != .externalConflict
        try catalog.recordFileWrite(
            assetID: assetID, kind: decided.kind, failure: decided.failure,
            stars: record.stars, requestedClear: record.requestedClear,
            backupName: backupName, writtenSHA256: written,
            contentSHA256: contenu,
            adoption: adopte ? adoption(url: url, observer: observer, root: root, at: date) : nil,
            imageToken: decided.imageToken, at: date
        )
    }

    /// Une relecture qui ne confirme pas la valeur demandée n'est pas une écriture vérifiée.
    /// Le jeton n'est alors pas mis à jour : l'ancienne lecture ne sert pas de preuve.
    struct Conclusion: Equatable {
        var kind: FileWriteKind
        var failure: FileWriteFailure?
        var imageToken: ExternalRatingToken?
    }

    static func conclusion(
        writerVerified: Bool,
        resume: FileWriteResume.Decision,
        reread: ExternalRatingToken,
        requested: ValeurEcrite,
        writerFailure: EcritureFailure?
    ) -> Conclusion {
        switch (writerVerified, resume) {
        case (true, .octetsPrepares):
            if let token = noteLue(requested, reread) {
                return Conclusion(kind: .verified, failure: nil, imageToken: token)
            }
            let failure: FileWriteFailure = reread == .unreadable ? .unreadable : .preservation
            return Conclusion(kind: .failed, failure: failure, imageToken: nil)
        case (_, .externalConflict):
            return Conclusion(kind: .failed, failure: .externalChange, imageToken: nil)
        default:
            return Conclusion(
                kind: .failed,
                failure: raisonFichier(writerFailure ?? .interrupted),
                imageToken: nil
            )
        }
    }

    private static func recordBackup(backupsOf bilan: BilanEcriture, fallbackName: String) -> URL {
        if let url = bilan.sauvegarde?.emplacement { return url }
        return URL(fileURLWithPath: fallbackName)
    }

    private static func adoption(
        url: URL, observer: any FileObserving, root: URL, at date: Date
    ) -> FileWriteAdoption? {
        let identity = observer.rootIdentity(of: root)
        guard var observation = observer.observe(fileAt: url, root: identity, at: date) else { return nil }
        observation.basis = .observed
        let modified = Date(timeIntervalSince1970: Double(observation.mtimeNs) / 1_000_000_000)
        return FileWriteAdoption(size: observation.size, modifiedAt: modified, observation: observation)
    }

    private static func noteLue(_ valeur: ValeurEcrite, _ lu: ExternalRatingToken) -> ExternalRatingToken? {
        switch valeur.etoiles {
        case nil: return (lu == .absent || lu == .zero) ? lu : nil
        case let etoiles?: return lu == .stars(etoiles) ? lu : nil
        }
    }

    private static func valeurJournalisee(_ record: FileWriteRecord) -> ValeurEcrite? {
        if record.requestedClear { return ValeurEcrite(etoiles: nil) }
        guard let stars = record.stars else { return nil }
        return ValeurEcrite(etoiles: stars)
    }

    private static func marquer(
        _ catalog: Catalog, record: FileWriteRecord, failure: FileWriteFailure,
        content: String?, adoption: FileWriteAdoption?, token: ExternalRatingToken?, at date: Date
    ) throws {
        try catalog.recordFileWrite(
            assetID: record.assetID, kind: .failed, failure: failure,
            stars: record.stars, requestedClear: record.requestedClear,
            backupName: record.backupName, writtenSHA256: record.writtenSHA256,
            contentSHA256: content, adoption: adoption, imageToken: token, at: date
        )
    }

    private static func adopterRestauration(
        catalog: Catalog, record: FileWriteRecord, url: URL, remis: Data,
        backupName: String, written: String, observer: any FileObserving, root: URL, at date: Date
    ) throws {
        try catalog.recordFileWrite(
            assetID: record.assetID, kind: .local, failure: nil,
            stars: record.stars, requestedClear: record.requestedClear,
            backupName: backupName, writtenSHA256: written,
            contentSHA256: FileWriteHash.hex(remis),
            adoption: adoption(url: url, observer: observer, root: root, at: date),
            imageToken: RatingFileWrite.noteDesOctets(remis), intent: .write, at: date
        )
    }

    /// Une restauration journalisée reprend sur la même photo. Les octets remis sont adoptés.
    /// Le fichier encore égal à l'écriture précédente redevient `verified`, sans remplacement.
    private static func reprendreRestauration(
        catalog: Catalog, record: FileWriteRecord, url: URL, actuel: Data,
        sauvegarde: Data, backupName: String, written: String,
        observer: any FileObserving, root: URL, at date: Date
    ) throws {
        if actuel == sauvegarde {
            try adopterRestauration(
                catalog: catalog, record: record, url: url, remis: actuel,
                backupName: backupName, written: written, observer: observer, root: root, at: date
            )
            return
        }
        if FileWriteHash.hex(actuel) == written {
            try catalog.recordFileWrite(
                assetID: record.assetID, kind: .verified, failure: nil,
                stars: record.stars, requestedClear: record.requestedClear,
                backupName: backupName, writtenSHA256: written,
                contentSHA256: FileWriteHash.hex(actuel),
                adoption: nil, imageToken: nil, intent: .write, at: date
            )
            return
        }
        try marquer(
            catalog, record: record, failure: .externalChange,
            content: FileWriteHash.hex(actuel), adoption: nil, token: nil, at: date
        )
    }

    /// Le condensat des octets préparés ne suffit pas. La note relue et les constats
    /// repartent de la sauvegarde. Une lecture impossible ne restaure rien.
    private static func verifierPreparation(
        catalog: Catalog, record: FileWriteRecord, url: URL, actuel: Data,
        sauvegarde: Data, backupName: String, written: String, backups: URL,
        observer: any FileObserving, root: URL, at date: Date
    ) throws {
        guard let attendu = valeurJournalisee(record) else {
            try marquer(catalog, record: record, failure: .unreadable, content: nil, adoption: nil, token: nil, at: date)
            return
        }
        let verification = RatingFileWrite.verifierReprise(sauvegarde: sauvegarde, actuel: actuel, attendu: attendu)
        guard let confirmation = try? Data(contentsOf: url) else {
            try marquer(catalog, record: record, failure: .unreadable, content: nil, adoption: nil, token: nil, at: date)
            return
        }
        guard confirmation == actuel else {
            try marquer(
                catalog, record: record, failure: .externalChange,
                content: FileWriteHash.hex(confirmation), adoption: nil, token: nil, at: date
            )
            return
        }
        if verification.constats.autorisentVerification, let token = noteLue(attendu, verification.noteLue) {
            try catalog.recordFileWrite(
                assetID: record.assetID, kind: .verified, failure: nil,
                stars: record.stars, requestedClear: record.requestedClear,
                backupName: backupName, writtenSHA256: written,
                contentSHA256: FileWriteHash.hex(confirmation),
                adoption: adoption(url: url, observer: observer, root: root, at: date),
                imageToken: token, at: date
            )
            return
        }
        let etat = RatingFileWrite.restaurer(
            au: url,
            sauvegarde: SauvegardeEcriture(
                emplacement: backups.appendingPathComponent(backupName), restaurable: true
            ),
            octetsAttendus: confirmation
        )
        guard etat.kind == .local, let remis = try? Data(contentsOf: url), remis == sauvegarde else {
            try marquer(
                catalog, record: record, failure: raisonFichier(etat.failureReason ?? .preservation),
                content: (try? Data(contentsOf: url)).map(FileWriteHash.hex),
                adoption: nil, token: nil, at: date
            )
            return
        }
        try catalog.recordFileWrite(
            assetID: record.assetID, kind: .failed, failure: .preservation,
            stars: record.stars, requestedClear: record.requestedClear,
            backupName: backupName, writtenSHA256: written,
            contentSHA256: FileWriteHash.hex(remis),
            adoption: adoption(url: url, observer: observer, root: root, at: date),
            imageToken: nil, at: date
        )
    }

    static func retirerTemporaireJournalise(_ nom: String?, dans dossier: URL) {
        guard let nom, FileWriteTemporary.isJournalName(nom) else { return }
        let cible = dossier.appendingPathComponent(nom, isDirectory: false)
        guard cible.lastPathComponent == nom else { return }
        var estDossier: ObjCBool = false
        guard FileManager.default.fileExists(atPath: cible.path, isDirectory: &estDossier), !estDossier.boolValue
        else { return }
        if (try? cible.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true { return }
        try? FileManager.default.removeItem(at: cible)
    }

    private static func raisonFichier(_ raison: EcritureFailure?) -> FileWriteFailure {
        FileWriteFailure(rawValue: (raison ?? .unreadable).rawValue) ?? .unreadable
    }

    private static func libraryID(_ catalog: Catalog, assetID: Int64) throws -> Int64? {
        try catalog.photo(id: assetID)?.libraryId
    }

    private static func etat(de record: FileWriteRecord) -> EtatEcriture {
        EtatEcriture(kind: EtatEcriture.Kind(rawValue: record.kind.rawValue) ?? .failed, failureReason: record.failureReason.map {
            EcritureFailure(rawValue: $0.rawValue) ?? .unreadable
        })
    }

}

private final class Started { var flag = false }

enum FileWriteHash {
    static func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
