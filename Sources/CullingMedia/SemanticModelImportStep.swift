import Foundation

/// Étapes d'import d'un modèle sémantique (libellés dans l'application via `ContentSearchL10n`).
public enum SemanticModelImportStep: String, Sendable, CaseIterable {
    case verifying
    case copying
    case checkingText

    public var localizationKey: String {
        switch self {
        case .verifying: return "ContentSearchText.Import.verify"
        case .copying: return "ContentSearchText.Import.copy"
        case .checkingText: return "ContentSearchText.Import.textCheck"
        }
    }
}