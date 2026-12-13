import CullingCore
import Foundation

public struct KeywordFileOutcome: Equatable, Sendable {
    public var verified: Bool
    public var failureKind: KeywordWriteFailureKind?
    public var unchanged: Bool

    public static func success(unchanged: Bool) -> KeywordFileOutcome {
        KeywordFileOutcome(verified: true, failureKind: nil, unchanged: unchanged)
    }

    public static func failure(_ kind: KeywordWriteFailureKind, unchanged: Bool) -> KeywordFileOutcome {
        KeywordFileOutcome(verified: false, failureKind: kind, unchanged: unchanged)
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
        catch { return .failure(.access, unchanged: true) }
        let sidecar = url.deletingPathExtension().appendingPathExtension("xmp")
        let sidecarAvant = try? Data(contentsOf: sidecar)
        let nouveau: Data
        do { nouveau = try prepare(avant, fileExtension: ext, additions: additions) }
        catch let refus as KeywordXMPRefusal {
            return .failure(failureKind(refus), unchanged: true)
        } catch let refus as HEICNoteRefusal {
            return .failure(heicFailureKind(refus), unchanged: true)
        } catch let refus as EcritureFailure {
            return .failure(failureKind(refus), unchanged: true)
        } catch {
            return .failure(.unreadable, unchanged: true)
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
            return .failure(.access, unchanged: true)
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
        let motif: KeywordWriteFailureKind? = sidecarAvant != sidecarApres
            ? .sidecarChanged
            : (ajoutsPresents && conserves ? nil : .verificationFailed)
        if motif == nil {
            return .success(unchanged: false)
        }
        let actuel = try? Data(contentsOf: url)
        guard actuel == nouveau else {
            return .failure(.externalChange, unchanged: false)
        }
        try? Data(contentsOf: sauvegarde).write(to: url, options: .atomic)
        return .failure(motif ?? .verificationFailed, unchanged: true)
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

    private static func failureKind(_ refus: KeywordXMPRefusal) -> KeywordWriteFailureKind {
        switch refus {
        case .notAList: return .structure
        case .absorbed: return .simpleNameAbsorbed
        case .hierarchyMissing: return .hierarchyNotWritten
        }
    }

    private static func failureKind(_ refus: EcritureFailure) -> KeywordWriteFailureKind {
        switch refus {
        case .formatRefused: return .formatRefused
        case .structure: return .structure
        case .access: return .access
        case .preservation: return .verificationFailed
        case .externalChange: return .externalChange
        case .unreadable: return .unreadable
        case .interrupted, .missing, .readOnly, .locked: return .access
        }
    }

    private static func heicFailureKind(_ refus: HEICNoteRefusal) -> KeywordWriteFailureKind {
        switch refus.echec {
        case .formatRefused: return .formatRefused
        case .preservation: return .verificationFailed
        case .structure: return .structure
        case .access: return .access
        case .externalChange: return .externalChange
        case .unreadable: return .unreadable
        case .interrupted, .missing, .readOnly, .locked: return .access
        }
    }
}