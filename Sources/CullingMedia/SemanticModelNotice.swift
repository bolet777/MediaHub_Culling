import Foundation

/// Avis utilisateur sur l'état du modèle sémantique (clé catalogue, pas de phrase dans la bibliothèque).
public enum SemanticModelNotice: String, Equatable, Sendable, CaseIterable {
    case replacementDamaged
    case reimportRequired
    case embeddedDamaged

    public var localizationKey: String { "SemanticModelNotice.\(rawValue)" }
}