import AppKit
import CullingCore

/// Touche de note. `clear` est « Sans note » : aucune valeur 0 n'est stockée.
enum RatingKey: Equatable {
    case set(PhotoRating)
    case clear

    var stars: PhotoRating? {
        switch self {
        case let .set(rating): return rating
        case .clear: return nil
        }
    }
}

/// Les quatre actions de décision (`contracts/decisions-photo.md`, « Actions »).
enum DecisionAction: CaseIterable, Hashable {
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
        case .keep: return L10n.text("DecisionAction.keep.label")
        case .maybe: return L10n.text("DecisionAction.maybe.label")
        case .reject: return L10n.text("DecisionAction.reject.label")
        case .clear: return L10n.text("DecisionAction.clear.label")
        }
    }

    /// Les trois décisions des grands boutons. « Sans décision » est une commande à part.
    static let primaryChoices: [DecisionAction] = [.keep, .maybe, .reject]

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

/// Les touches propres à la vue agrandie (slice 009) : ouvrir ou fermer, revenir, passer à 100 %.
enum ViewerKey: Equatable {
    case space, escape, zoom
}

/// Les touches de la comparaison de deux photos (slice 010) : `C` marque ou ouvre, Tab (ou Maj + Tab) change la
/// photo active. Ajoutées **sans toucher** `P` `R` `X` `U`, Espace, Échap ni Z.
enum CompareKey: Equatable {
    case mark
    case switchPane(reverse: Bool)
}

/// Correspondance touche vers action, et garde du contrat
/// (`contracts/decisions-photo.md`, « Raccourcis : quand ils agissent »).
/// Pure : la garde ne dépend que des valeurs qu'on lui passe, donc se teste
/// sans fenêtre ni clavier.
enum DecisionShortcut {
    /// Chiffre produit par la touche. `0` efface. `1` à `5` posent. Tout autre
    /// caractère, y compris `&`, `é` ou `6`, ne note pas. C'est le caractère
    /// produit, pas la touche physique : Maj est permis pour qu'un clavier
    /// français puisse produire un chiffre.
    static func rating(forCharacters characters: String?) -> RatingKey? {
        guard let characters, characters.count == 1, let digit = characters.first?.wholeNumberValue,
              (0 ... 5).contains(digit) else { return nil }
        if digit == 0 { return .clear }
        return PhotoRating(digit).map { .set($0) }
    }

    /// Note sous la même garde que les décisions. Commande, Option, Contrôle,
    /// répétition, feuille, panneau, fenêtre inactive ou champ de saisie ne notent pas.
    static func rating(
        characters: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool, environment: Environment
    ) -> RatingKey? {
        guard isAllowed(modifiers: modifiers, isRepeat: isRepeat, environment: environment) else { return nil }
        return rating(forCharacters: characters)
    }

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
    ///
    /// Slice 009 : la garde parle de **la vue qui porte le clavier** : la grille, ou la vue agrandie quand elle
    /// est ouverte (une seule à la fois). Le champ garde son nom ; la vue agrandie y met **sa** valeur.
    struct Environment: Equatable {
        /// La vue qui porte le clavier (grille ou vue agrandie) est le premier répondeur de la fenêtre.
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
        guard isAllowed(modifiers: modifiers, isRepeat: isRepeat, environment: environment) else { return nil }
        return action(forCharacters: characters)
    }

    /// ⌘A : **⌘ seul** (ni ⇧, ni ⌥, ni ⌃), sans répétition, sans exiger une sélection.
    /// La grille doit être le premier répondeur : un champ de saisie ne passe pas ici.
    /// `isAllowed` n'est pas utilisée : elle refuse ⌘ et exige une sélection.
    static func selectAllKey(
        keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool,
        environment: Environment
    ) -> Bool {
        let isA = characters?.lowercased() == "a" || (keyCode == 0 && (characters?.isEmpty != false))
        let commandOnly = modifiers.contains(.command)
            && modifiers.isDisjoint(with: [.shift, .option, .control])
        guard isA, commandOnly, !isRepeat else { return false }
        return environment.gridIsFirstResponder
            && environment.windowIsMainAndActive
            && !environment.hasAttachedSheet
            && !environment.hasModalPanel
    }

    /// La garde commune à tous les raccourcis à une touche (décisions, ouverture et fermeture de la vue agrandie).
    static func isAllowed(modifiers: NSEvent.ModifierFlags, isRepeat: Bool, environment: Environment) -> Bool {
        modifiers.isDisjoint(with: blockingModifiers)
            && !isRepeat
            && environment.gridIsFirstResponder
            && environment.windowIsMainAndActive
            && !environment.hasAttachedSheet
            && !environment.hasModalPanel
            && environment.hasSelection
    }

    /// Touche de la vue agrandie (slice 009) : Espace, Échap, Z. Aucune ne touche `P` `R` `X` `U`.
    static func viewerKey(keyCode: UInt16, characters: String?) -> ViewerKey? {
        switch keyCode {
        case 49: return .space
        case 53: return .escape
        default: return characters?.lowercased() == "z" ? .zoom : nil
        }
    }

    /// Touche de la vue agrandie, **sous la même garde** que les décisions (sans répétition, vue qui porte le
    /// clavier, fenêtre principale, ni feuille ni panneau modal, photo sélectionnée).
    static func viewerKey(
        keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool,
        environment: Environment
    ) -> ViewerKey? {
        guard isAllowed(modifiers: modifiers, isRepeat: isRepeat, environment: environment) else { return nil }
        return viewerKey(keyCode: keyCode, characters: characters)
    }

    /// Touche de la comparaison (slice 010) : `C` (selon la lettre produite) et Tab (code 48). Sans la garde.
    static func compareKey(keyCode: UInt16, characters: String?) -> CompareKey? {
        if keyCode == 48 { return .switchPane(reverse: false) }
        return characters?.lowercased() == "c" ? .mark : nil
    }

    /// Touche de la comparaison, **sous la même garde** que les décisions : sans répétition, sans Commande, Contrôle
    /// ni Option, la vue qui porte le clavier est le premier répondeur (jamais un champ de saisie), fenêtre
    /// principale, ni feuille ni panneau modal, une photo sélectionnée. **Contrôle + Tab n'est donc jamais pris** :
    /// il reste au système pour sortir de la zone de comparaison. Maj + Tab va dans l'autre sens.
    static func compareKey(
        keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool, environment: Environment
    ) -> CompareKey? {
        guard isAllowed(modifiers: modifiers, isRepeat: isRepeat, environment: environment),
              let key = compareKey(keyCode: keyCode, characters: characters) else { return nil }
        if case .switchPane = key { return .switchPane(reverse: modifiers.contains(.shift)) }
        return key
    }

    /// État réel d'une fenêtre : fenêtre principale de l'application active.
    @MainActor
    static func isMainAndActive(_ window: NSWindow) -> Bool {
        NSApp.isActive && window.isMainWindow
    }
}
