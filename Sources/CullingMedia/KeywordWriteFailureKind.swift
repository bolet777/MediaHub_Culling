import Foundation

/// Motif d'échec d'écriture fichier des mots-clés (sans libellé utilisateur).
public enum KeywordWriteFailureKind: String, Equatable, Sendable, CaseIterable {
    case access
    case unreadable
    case formatRefused
    case structure
    case verificationFailed
    case externalChange
    case hierarchyNotWritten
    case simpleNameAbsorbed

    public var localizationKey: String { "KeywordWriteFailure.\(rawValue)" }

    /// Code stocké dans `cull_keyword.failure_reason` (jamais de libellé traduit).
    public var storageCode: String { rawValue }

    /// Lecture tolérante : codes actuels puis valeurs françaises écrites avant la slice 050.
    public static func fromStored(_ value: String) -> KeywordWriteFailureKind? {
        if let kind = KeywordWriteFailureKind(rawValue: value) { return kind }
        return legacyFrenchToKind[value]
    }

  /// Valeurs françaises exactes produites par `KeywordFileWrite` / l'app avant stockage par code.
    private static let legacyFrenchToKind: [String: KeywordWriteFailureKind] = [
        "accès": .access,
        "lecture impossible": .unreadable,
        "format refusé": .formatRefused,
        "structure": .structure,
        "vérification": .verificationFailed,
        "fichier changé": .externalChange,
        // Échecs liés à un `.xmp`, plus produits depuis la slice 074 (la migration v22 les renomme aussi).
        "sidecar": .externalChange,
        "sidecarChanged": .externalChange,
        "le nom simple serait absorbé par la hiérarchie déjà présente": .simpleNameAbsorbed,
        "la hiérarchie n'est pas écrite": .hierarchyNotWritten,
    ]
}