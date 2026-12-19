import CullingCore
import SwiftUI

/// Textes de la rangée de note (`contracts/notation.md`).
enum DecisionRatingCopy {
    static let starCount = 5
    static var help: String { L10n.text("DecisionRatingCopy.help") }
    static var clearLabel: String { L10n.text("DecisionRatingCopy.clearLabel") }

    static func starLabel(_ rank: Int) -> String {
        rank == 1
            ? L10n.text("DecisionRatingCopy.starLabel.one")
            : L10n.text("DecisionRatingCopy.starLabel.many", rank)
    }

    static func state(_ stars: Int?) -> String {
        CoreModelL10n.ratingLabel(stars)
    }

    /// Valeur annoncée du groupe : « Sans note » ou « n étoiles sur 5 ».
    static func announced(_ stars: Int?) -> String {
        guard let stars else { return L10n.text("RatingLabel.none") }
        return L10n.text("DecisionRatingCopy.announced", stars)
    }

    static var sectionTitle: String { L10n.text("DecisionRatingCopy.sectionTitle") }


    /// « Sans note » quand il n'y a pas de note. Zéro n'est pas une note enregistrée.
    static func fraction(_ stars: Int?) -> String {
        guard let stars else { return state(nil) }
        return L10n.text("DecisionRatingCopy.fraction", stars)
    }
}

/// Présentation de la zone Note. Elle ne décide pas quelle note garder.
enum NotePanelPresentation {
    /// « Réessayer » n'a de sens qu'après un échec qu'un nouvel essai peut lever.
    static func showsManualWrite(canWrite: Bool, kind: FileWriteKind?, failure: FileWriteFailure?) -> Bool {
        guard canWrite, kind == .failed else { return false }
        return FileWriteCopy.retries(failure)
    }
}

/// L'écriture vérifiée d'une note est-elle encore celle du fichier ? `fresh` : taille et date adoptées concordent ;
/// `changed` : le fichier a une autre taille ou date, ou sa taille actuelle n'est pas connue ; `unconfirmed` : aucune
/// taille n'a été adoptée, l'état du fichier n'est pas confirmé.
enum WrittenFileFreshness: Equatable, Sendable {
    case fresh, changed, unconfirmed
}

enum DecisionChoiceCopy {
    static var selected: String { L10n.text("DecisionChoiceCopy.selected") }
    static var notSelected: String { L10n.text("DecisionChoiceCopy.notSelected") }

    static func accessibilityLabel(for action: DecisionAction) -> String {
        switch action {
        case .reject:
            return L10n.text("DecisionChoiceCopy.accessibilityLabel.reject")
        case .clear:
            return L10n.text("DecisionChoiceCopy.accessibilityLabel.clear")
        default:
            return L10n.text("DecisionChoiceCopy.accessibilityLabel.default", action.label, action.shortcut)
        }
    }

    static func help(for action: DecisionAction) -> String {
        switch action {
        case .reject:
            return L10n.text("DecisionChoiceCopy.help.reject")
        default:
            return L10n.text("DecisionChoiceCopy.help.default", action.label, action.shortcut)
        }
    }
}
