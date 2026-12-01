import AppKit
import CullingCore

/// Les quatre actions de décision (`contracts/decisions-photo.md`, « Actions »).
enum DecisionAction: CaseIterable, Equatable {
    case keep, maybe, reject, clear

    /// Valeur à écrire ; `nil` pour « Sans décision » (la ligne est supprimée).
    var decision: PhotoDecision? {
        switch self {
        case .keep: return .keep
        case .maybe: return .maybe
        case .reject: return .reject
        case .clear: return nil
        }
    }

    /// Lettre du raccourci, en majuscule pour l'affichage.
    var shortcut: String {
        switch self {
        case .keep: return "P"
        case .maybe: return "R"
        case .reject: return "X"
        case .clear: return "U"
        }
    }

    var label: String {
        switch self {
        case .keep: return "Conserver"
        case .maybe: return "À revoir"
        case .reject: return "Rejeter"
        case .clear: return "Sans décision"
        }
    }

    /// Symbole de la décision. « Rejeter » est une croix, jamais une corbeille :
    /// il ne supprime rien (FR-014).
    var symbol: String {
        switch self {
        case .keep: return "checkmark"
        case .maybe: return "clock"
        case .reject: return "xmark"
        case .clear: return "circle"
        }
    }
}

extension PhotoDecision {
    var action: DecisionAction {
        switch self {
        case .keep: return .keep
        case .maybe: return .maybe
        case .reject: return .reject
        }
    }
}

/// Correspondance touche vers action, et garde du contrat
/// (`contracts/decisions-photo.md`, « Raccourcis : quand ils agissent »).
/// Pure : la garde ne dépend que des valeurs qu'on lui passe, donc se teste
/// sans fenêtre ni clavier.
enum DecisionShortcut {
    /// Lettre produite par la touche, sans tenir compte de la casse ni de la
    /// disposition du clavier.
    static func action(forCharacters characters: String?) -> DecisionAction? {
        switch characters?.lowercased() {
        case "p": return .keep
        case "r": return .maybe
        case "x": return .reject
        case "u": return .clear
        default: return nil
        }
    }

    /// Ce qui, dans l'état de la fenêtre, interdit un raccourci.
    struct Environment: Equatable {
        /// La grille est le premier répondeur de la fenêtre.
        var gridIsFirstResponder: Bool
        /// La fenêtre est la fenêtre principale de l'application active.
        var windowIsMainAndActive: Bool
        /// Une feuille est attachée à la fenêtre.
        var hasAttachedSheet: Bool
        /// Un panneau modal système est ouvert.
        var hasModalPanel: Bool
        /// Une photo est sélectionnée.
        var hasSelection: Bool
    }

    /// Touches de modification qui rendent le raccourci aux menus et au système.
    static let blockingModifiers: NSEvent.ModifierFlags = [.command, .control, .option]

    static func action(
        characters: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool, environment: Environment
    ) -> DecisionAction? {
        guard modifiers.isDisjoint(with: blockingModifiers),
              !isRepeat,
              environment.gridIsFirstResponder,
              environment.windowIsMainAndActive,
              !environment.hasAttachedSheet,
              !environment.hasModalPanel,
              environment.hasSelection
        else { return nil }
        return action(forCharacters: characters)
    }

    /// État réel d'une fenêtre : fenêtre principale de l'application active.
    @MainActor
    static func isMainAndActive(_ window: NSWindow) -> Bool {
        NSApp.isActive && window.isMainWindow
    }
}
