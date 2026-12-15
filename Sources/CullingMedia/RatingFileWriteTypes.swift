import CullingCore
import Foundation

// Types publics de l'écriture de note (slice 069 : sortis de `RatingFileWrite.swift`).

public struct ValeurEcrite: Equatable, Sendable {
    /// `nil` : « Sans note ». Jamais 0 ni −1.
    public var etoiles: Int?

    public init?(etoiles: Int?) {
        if let etoiles, !(1 ... 5).contains(etoiles) { return nil }
        self.etoiles = etoiles
    }
}

public struct EtatEcriture: Equatable, Sendable {
    public var kind: Kind
    public var failureReason: EcritureFailure?
    public var diagnostic: String?
    /// Slice 073 : échec où l'original n'a pas été remis ; emplacement de la copie gardée.
    public var sauvegardeGardee: URL?

    public enum Kind: String, Equatable, Sendable {
        case local, pending, verified, failed
    }

    public init(kind: Kind, failureReason: EcritureFailure?, diagnostic: String? = nil) {
        self.kind = kind
        self.failureReason = kind == .failed ? failureReason : nil
        self.diagnostic = kind == .failed ? diagnostic : nil
    }

    static func echec(_ raison: EcritureFailure) -> EtatEcriture {
        EtatEcriture(kind: .failed, failureReason: raison)
    }
}

public enum EcritureFailure: String, Equatable, Sendable, Error {
    case formatRefused, externalChange, preservation, unreadable, interrupted, access
    case structure, missing, readOnly, locked
}

public enum EcritureDiagnostic {
    public static func classify(_ error: Error) -> (reason: EcritureFailure, detail: String) {
        let ns = error as NSError
        let detail = "\(ns.domain) \(ns.code) — \(ns.localizedDescription)"
        if ns.domain != NSPOSIXErrorDomain, let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            let inner = classify(underlying)
            if inner.reason != .unreadable { return (inner.reason, detail) }
        }
        if ns.domain == NSPOSIXErrorDomain {
            switch ns.code {
            case Int(POSIXError.EACCES.rawValue), Int(POSIXError.EPERM.rawValue): return (.locked, detail)
            case Int(POSIXError.EROFS.rawValue): return (.readOnly, detail)
            case Int(POSIXError.ENOENT.rawValue): return (.missing, detail)
            default: return (.unreadable, detail)
            }
        }
        if ns.domain == NSCocoaErrorDomain {
            switch ns.code {
            case NSFileWriteNoPermissionError, NSFileReadNoPermissionError: return (.locked, detail)
            case NSFileWriteVolumeReadOnlyError: return (.readOnly, detail)
            case NSFileNoSuchFileError, NSFileReadNoSuchFileError: return (.missing, detail)
            default: return (.unreadable, detail)
            }
        }
        return (.unreadable, detail)
    }
}

/// État attendu du fichier au moment d'écrire. Slice 073 : `somme` nil n'épingle pas les octets ;
/// la taille et la date suffisent, la transaction relisant les octets avant le remplacement.
public struct EmpreinteFichier: Equatable, Sendable {
    public var octets: Int
    public var modifiee: TimeInterval
    public var somme: Data?
    public var note: ExternalRatingToken

    public init(octets: Int, modifiee: TimeInterval, somme: Data?, note: ExternalRatingToken) {
        self.octets = octets
        self.modifiee = modifiee
        self.somme = somme
        self.note = note
    }
}

public enum FormatEcriture: String, Equatable, Sendable {
    case jpeg, png, heic, tiff

    var ecritLaNote: Bool { true }
}

public struct PreuveFormat: Equatable, Sendable {
    public var format: FormatEcriture
    public var acceptee: Bool
}

public struct ConstatPreservation: Equatable, Sendable {
    public var note: Constat
    public var pixels: Constat
    public var contenuCompresse: Constat
    public var imagesAuxiliaires: Constat
    public var metadonneesEtrangeres: Constat

    public enum Constat: String, Equatable, Sendable {
        case identique, modifie, nonVerifie
    }

    static let nonVerifies = ConstatPreservation(
        note: .nonVerifie, pixels: .nonVerifie, contenuCompresse: .nonVerifie,
        imagesAuxiliaires: .nonVerifie, metadonneesEtrangeres: .nonVerifie
    )

    var autorisentVerification: Bool {
        note == .identique && pixels == .identique && contenuCompresse == .identique
            && imagesAuxiliaires == .identique && metadonneesEtrangeres == .identique
    }
}

public struct SauvegardeEcriture: Equatable, Sendable {
    public var emplacement: URL
    public var restaurable: Bool
}

public struct BilanEcriture: Equatable, Sendable {
    public var etat: EtatEcriture
    public var preuve: PreuveFormat?
    public var constats: ConstatPreservation
    public var sauvegarde: SauvegardeEcriture?
    /// Détail technique quand la cause précise n'est pas établie, ou le message du système.
    public var diagnostic: String?
    /// Slice 073 : octets d'origine et octets écrits, confirmés par la dernière relecture d'une écriture vérifiée.
    /// La conclusion s'en sert au lieu de relire le fichier et la sauvegarde.
    var confirmes: OctetsConfirmes?
}

struct OctetsConfirmes: Equatable, Sendable {
    var original: Data
    var ecrit: Data
}

public enum InjectionEcriture: Equatable, Sendable {
    case aucune
    case avantRemplacement
    case apresRemplacement
    /// Le fichier change après le remplacement. La sauvegarde n'est pas réécrite par-dessus.
    case remplacementExterne(Data)
    /// Le fichier change après la préparation et la sauvegarde, avant le remplacement.
    case pendantPreparation(Data)
    /// Le fichier change après la relecture des octets préparés, avant la conclusion.
    case pendantRelecture(Data)
    /// Le fichier disparaît avant la relecture. Aucune sauvegarde n'est réécrite.
    case lectureImpossible
}

public struct VerificationReprise: Equatable, Sendable {
    public var constats: ConstatPreservation
    public var noteLue: ExternalRatingToken
}

func bilan(
    etat: EtatEcriture, format: FormatEcriture?, constats: ConstatPreservation,
    sauvegarde: SauvegardeEcriture? = nil, diagnostic: String? = nil
) -> BilanEcriture {
    let preuve = format.map { PreuveFormat(format: $0, acceptee: etat.kind == .verified && constats.autorisentVerification) }
    return BilanEcriture(
        etat: etat, preuve: preuve, constats: constats, sauvegarde: sauvegarde, diagnostic: diagnostic, confirmes: nil
    )
}
