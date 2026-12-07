import CullingCore
import Foundation

public struct KeywordFileOutcome: Equatable, Sendable {
    public var verified: Bool
    public var reason: String?
    public var unchanged: Bool

    public static func success(unchanged: Bool) -> KeywordFileOutcome {
        KeywordFileOutcome(verified: true, reason: nil, unchanged: unchanged)
    }

    public static func failure(_ reason: String, unchanged: Bool) -> KeywordFileOutcome {
        KeywordFileOutcome(verified: false, reason: reason, unchanged: unchanged)
    }
}

/// Écriture des mots-clés. Un format reste un candidat tant que l'appel n'a pas réussi la relecture.
public enum KeywordFileWrite {
    public static func prepare(_ data: Data, fileExtension: String, additions: [KeywordXMP.Addition]) throws -> Data {
        let ext = fileExtension.lowercased()
        switch ext {
        case "jpg", "jpeg":
            return try JPEGStandardPacket.replace(data) { try KeywordXMP.edit($0, additions: additions) }
        case "png":
            return try PNGNoteWriter.editKeywords(data, additions: additions)
        case "tif", "tiff":
            return try TIFFNoteWriter.editKeywords(data, additions: additions)
        case "heic", "heif":
            return try HEICNoteWriter.applyKeywords(data, additions: additions)
        default:
            throw EcritureFailure.formatRefused
        }
    }

    /// Remplace le fichier si la relecture confirme les ajouts et les mots-clés déjà lus.
    /// Sinon remet la sauvegarde, seulement si le fichier est encore celui qui vient d'être écrit.
    /// `apresRemplacement` laisse un essai modifier le fichier avant cette relecture.
    public static func ecrire(
        au url: URL,
        additions: [KeywordXMP.Addition],
        dejaPresents: [String],
        dossier: URL,
        apresRemplacement: (@Sendable (URL) -> Void)? = nil
    ) -> KeywordFileOutcome {
        let ext = url.pathExtension
        let avant: Data
        do { avant = try Data(contentsOf: url) }
        catch { return .failure("accès", unchanged: true) }
        let sidecar = url.deletingPathExtension().appendingPathExtension("xmp")
        let sidecarAvant = try? Data(contentsOf: sidecar)
        let nouveau: Data
        do { nouveau = try prepare(avant, fileExtension: ext, additions: additions) }
        catch let refus as KeywordXMPRefusal {
            return .failure(message(refus), unchanged: true)
        } catch let refus as HEICNoteRefusal {
            return .failure(refus.message, unchanged: true)
        } catch let refus as EcritureFailure {
            return .failure(message(refus), unchanged: true)
        } catch {
            return .failure("lecture impossible", unchanged: true)
        }
        if nouveau == avant {
            return .success(unchanged: true)
        }
        let sauvegarde = dossier.appendingPathComponent("\(UUID().uuidString).octets")
        do {
            try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            try avant.write(to: sauvegarde, options: .atomic)
            try nouveau.write(to: url, options: .atomic)
        } catch {
            return .failure("accès", unchanged: true)
        }
        apresRemplacement?(url)
        let valeurs = MetadataReader().readImage(at: url, fileExtension: ext).keywords.map(\.value)
        let ajoutsPresents = additions.allSatisfy { addition in
            Self.present(addition, in: valeurs)
        }
        let conserves = dejaPresents.allSatisfy { present in
            valeurs.contains { KeywordNormalization.comparisonForm($0) == KeywordNormalization.comparisonForm(present) }
        }
        let sidecarApres = try? Data(contentsOf: sidecar)
        let motif = sidecarAvant != sidecarApres
            ? "sidecar"
            : (ajoutsPresents && conserves ? nil : "vérification")
        if motif == nil {
            return .success(unchanged: false)
        }
        let actuel = try? Data(contentsOf: url)
        guard actuel == nouveau else {
            return .failure("fichier changé", unchanged: false)
        }
        try? Data(contentsOf: sauvegarde).write(to: url, options: .atomic)
        return .failure(motif ?? "vérification", unchanged: true)
    }

    private static func present(_ addition: KeywordXMP.Addition, in values: [String]) -> Bool {
        let forms: [String]
        if addition.components.count <= 1 {
            forms = [KeywordNormalization.clean(addition.components.first ?? "")]
        } else {
            let cleaned = addition.components.map(KeywordNormalization.clean)
            forms = [cleaned.joined(separator: "|"), cleaned.joined(separator: "/")]
        }
        return forms.contains { form in
            values.contains { KeywordNormalization.comparisonForm($0) == KeywordNormalization.comparisonForm(form) }
        }
    }

    private static func message(_ refus: KeywordXMPRefusal) -> String {
        switch refus {
        case .notAList: return "structure"
        case .absorbed: return "le nom simple serait absorbé par la hiérarchie déjà présente"
        case .hierarchyMissing: return "la hiérarchie n'est pas écrite"
        }
    }

    private static func message(_ refus: EcritureFailure) -> String {
        switch refus {
        case .formatRefused: return "format refusé"
        case .structure: return "structure"
        case .access: return "accès"
        case .preservation: return "vérification"
        case .externalChange: return "fichier changé"
        case .unreadable: return "lecture impossible"
        case .interrupted, .missing, .readOnly, .locked: return "accès"
        }
    }
}
