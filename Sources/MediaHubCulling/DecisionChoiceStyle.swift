import CullingCore
import SwiftUI

/// Ce qui distingue le segment actif sans s'en remettre à la seule teinte : un fond plein bien plus clair que
/// les autres, un libellé plus fort et, en contraste renforcé ou « sans la couleur », un liseré blanc intérieur.
struct DecisionChoiceStyle: Equatable {
    /// Liseré blanc intérieur du segment actif ; nul pour un segment neutre et dans le réglage par défaut.
    var selectedInsetWidth: CGFloat
    var emphasizesLabel: Bool

    static func resolve(
        isActive: Bool, increasedContrast: Bool, differentiateWithoutColor: Bool
    ) -> DecisionChoiceStyle {
        guard isActive else {
            return DecisionChoiceStyle(selectedInsetWidth: 0, emphasizesLabel: false)
        }
        let inset: CGFloat = (increasedContrast || differentiateWithoutColor) ? 1.5 : 0
        return DecisionChoiceStyle(selectedInsetWidth: inset, emphasizesLabel: true)
    }

    /// Contour commun du contrôle segmenté : fin, un peu plus marqué en contraste renforcé.
    static func outlineWidth(increasedContrast: Bool) -> CGFloat {
        increasedContrast ? 1.5 : 1
    }
}

/// Permet aux tests d'appliquer contraste renforcé et différenciation sans couleur.
/// `nil` : on suit le réglage du système.
struct DecisionAccessibilityOverride: Equatable {
    var increasedContrast: Bool?
    var differentiateWithoutColor: Bool?
}

private struct DecisionAccessibilityOverrideKey: EnvironmentKey {
    static let defaultValue = DecisionAccessibilityOverride()
}

extension EnvironmentValues {
    var decisionAccessibilityOverride: DecisionAccessibilityOverride {
        get { self[DecisionAccessibilityOverrideKey.self] }
        set { self[DecisionAccessibilityOverrideKey.self] = newValue }
    }
}

enum DecisionChoiceMetrics {
    /// Le texte suit le réglage de taille, puis se resserre dans la largeur de la colonne.
    static func scale(for size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .xSmall: return 0.85
        case .small: return 0.92
        case .medium: return 0.96
        case .large: return 1
        case .xLarge: return 1.12
        case .xxLarge: return 1.24
        case .xxxLarge: return 1.36
        case .accessibility1: return 1.5
        case .accessibility2: return 1.68
        case .accessibility3: return 1.86
        case .accessibility4: return 2.04
        case .accessibility5: return 2.22
        @unknown default: return 1
        }
    }

    /// Gras d'accessibilité : tous les libellés passent en gras. Sinon, seul l'actif est renforcé.
    static func labelWeight(active: Bool, boldText: Bool) -> Font.Weight {
        if boldText { return .bold }
        return active ? .semibold : .medium
    }
}
