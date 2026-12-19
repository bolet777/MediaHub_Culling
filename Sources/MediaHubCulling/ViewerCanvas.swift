import AppKit
import CullingCore
import CullingMedia
import SwiftUI

/// Pont SwiftUI de la surface de dessin.
struct ViewerCanvas: NSViewRepresentable {
    let plan: ViewerPlan
    let focusToken: Int
    let description: String
    let onStep: (Int) -> Void
    let onClose: () -> Void
    let onToggleActual: (ViewerPoint?) -> Void
    let onDecision: (DecisionAction) -> Void
    var onRate: (PhotoRating?) -> Void = { _ in }
    let onZoneChange: (ViewerZone) -> Void
    /// Slice 033 : vue agrandie seule ; la comparaison ne le passe pas.
    var onCommitDisplayZoom: ((Double) -> Void)?
    /// Slice 010 : tous facultatifs ; la vue agrandie seule n'en passe aucun (sauf `onCompare`).
    var isActive = true
    var onCompare: (() -> Void)?
    var onSwitchPane: (() -> Void)?
    var onActivate: (() -> Void)?

    func makeNSView(context: Context) -> ViewerCanvasView { ViewerCanvasView() }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ViewerCanvasView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 480, height: 320))
    }

    func updateNSView(_ nsView: ViewerCanvasView, context: Context) {
        nsView.onStep = onStep
        nsView.onClose = onClose
        nsView.onToggleActual = onToggleActual
        nsView.onDecision = onDecision
        nsView.onRate = onRate
        nsView.onZoneChange = onZoneChange
        nsView.onCommitDisplayZoom = onCommitDisplayZoom
        nsView.onCompare = onCompare
        nsView.onSwitchPane = onSwitchPane
        nsView.onActivate = onActivate
        nsView.isActivePane = isActive
        nsView.setDescription(description)
        nsView.apply(plan: plan, focusToken: focusToken)
    }
}
