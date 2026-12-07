import AppKit
import CullingCore
import SwiftUI

/// Teintes, voile et cadre des repères de décision (slice 038). Pas de vue.
enum DecisionMarkStyle {
    /// Couche image d'une vignette rejetée. Hors de la plage initiale 0,75–0,85 : voir le contrat du voile.
    static let rejectVeilOpacity: CGFloat = 0.50

    /// Grand X centré sur la vignette rejetée. Au-dessus de l'image, sous le cadre.
    static let rejectCrossColorHex: UInt32 = 0xE09A88
    static let rejectCrossHaloHex: UInt32 = 0x4A342F
    static let rejectCrossOpacity: CGFloat = 0.64
    static let rejectCrossHaloOpacity: CGFloat = 0.46
    static let rejectCrossSpanFraction: CGFloat = 0.62
    static let rejectCrossStrokeFraction: CGFloat = 0.11
    static let rejectCrossHaloWidthScale: CGFloat = 1.75
    static let rejectCrossMinStroke: CGFloat = 2.25
    /// Le trait s'arrête avant les 3 pt du cadre de sélection.
    static let rejectCrossBorderClearance: CGFloat = 3

    struct RejectCrossMetrics: Equatable {
        var span: CGFloat
        var stroke: CGFloat
        var haloStroke: CGFloat
    }

    /// Taille du X pour une vignette. `span` est le côté du carré des axes, `stroke` le trait terracotta.
    static func rejectCrossMetrics(width: CGFloat, height: CGFloat) -> RejectCrossMetrics {
        let side = max(0, min(width, height))
        let stroke = max(rejectCrossMinStroke, side * rejectCrossStrokeFraction)
        let haloStroke = stroke * rejectCrossHaloWidthScale
        let room = side - 2 * rejectCrossBorderClearance - haloStroke
        let span = max(0, min(side * rejectCrossSpanFraction, room))
        return RejectCrossMetrics(span: span, stroke: stroke, haloStroke: haloStroke)
    }

    static func rejectCrossPath(in rect: CGRect, span: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let centerX = rect.midX
        let centerY = rect.midY
        let half = span / 2
        path.move(to: CGPoint(x: centerX - half, y: centerY - half))
        path.addLine(to: CGPoint(x: centerX + half, y: centerY + half))
        path.move(to: CGPoint(x: centerX + half, y: centerY - half))
        path.addLine(to: CGPoint(x: centerX - half, y: centerY + half))
        return path
    }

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
        "Décision : \(DecisionPanel.stateText(decision))"
    }

    static func selectionText(isSelected: Bool, role: SelectionRole, grouped: Bool) -> String {
        guard isSelected else { return "Sélection : non sélectionnée" }
        if role == .selected, grouped {
            return "Sélection : sélectionnée"
        }
        return "Sélection : sélectionnée, photo principale"
    }
}