import AppKit
import CullingCore
import SwiftUI

/// Teintes, voile et cadre des repères de décision (slice 038). Pas de vue.
enum DecisionMarkStyle {
    /// Couche image d'une vignette rejetée. Hors de la plage initiale 0,75–0,85 : voir le contrat du voile.
    static let rejectVeilOpacity: CGFloat = 0.50

    /// Le grand X est `RejectCrossInlay` : une silhouette, pas deux traits superposés.

    static func showsRejectCross(decision: PhotoDecision?) -> Bool {
        decision == .reject
    }

    static let selectionBorderHex: UInt32 = 0xC8825F

    static func nsGlyph(_ decision: PhotoDecision) -> NSColor {
        switch decision {
        case .keep: return NSColor(hex: 0x8FAE93)
        case .maybe: return NSColor(hex: 0xC8825F)
        case .reject: return NSColor(hex: 0xE09A88)
        }
    }

    static func nsDisc(_ decision: PhotoDecision) -> NSColor {
        switch decision {
        case .keep: return NSColor(hex: 0x4A4E45)
        case .maybe: return NSColor(hex: 0x513C33)
        case .reject: return NSColor(hex: 0x4A342F)
        }
    }

    static func swiftGlyph(_ decision: PhotoDecision) -> Color {
        Color(nsColor: nsGlyph(decision))
    }

    /// Barre active sous le bouton de l'inspecteur (distincte des icônes cuivre).
    static func inspectorActiveBar(for decision: PhotoDecision) -> Color {
        switch decision {
        case .keep: return Color(hex: 0x8FAE93)
        case .maybe: return Color(hex: 0xE2C060)
        case .reject: return Color(hex: 0xD46A5C)
        }
    }

    static var nsSelectionBorder: NSColor { NSColor(hex: selectionBorderHex) }

    /// Opacité de la couche image seulement (`PhotoVeil` du data-model).
    static func photoVeilOpacity(decision: PhotoDecision?, state: PhotoState, hasImage: Bool) -> CGFloat {
        guard decision == .reject, state == .present, hasImage else { return 1 }
        return rejectVeilOpacity
    }

    static func decisionText(_ decision: PhotoDecision?) -> String {
        L10n.text("DecisionMarkStyle.decisionText", DecisionPanel.stateText(decision))
    }

    static func selectionText(isSelected: Bool, role: SelectionRole, grouped: Bool) -> String {
        guard isSelected else { return L10n.text("DecisionMarkStyle.selectionNotSelected") }
        if role == .selected, grouped {
            return L10n.text("DecisionMarkStyle.selectionSelected")
        }
        return L10n.text("DecisionMarkStyle.selectionPrimary")
    }
}