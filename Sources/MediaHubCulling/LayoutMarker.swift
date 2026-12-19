import CullingCore
import SwiftUI

/// Région mesurable par les tests de disposition. Elle ne dessine rien et ne reçoit pas les clics.
/// Le libellé et la valeur, quand ils sont fournis, reprennent ceux annoncés par le contrôle :
/// les tests lisent cette vue, VoiceOver lit le contrôle SwiftUI.
struct LayoutMarker: NSViewRepresentable {
    var name: String
    var label: String = ""
    var value: String = ""
    var enabled: Bool? = nil

    func makeNSView(context: Context) -> MarkerView {
        let view = MarkerView()
        apply(to: view)
        return view
    }

    func updateNSView(_ view: MarkerView, context: Context) {
        apply(to: view)
    }

    private func apply(to view: MarkerView) {
        view.setAccessibilityIdentifier(name)
        view.setAccessibilityLabel(label.isEmpty ? nil : label)
        view.setAccessibilityValue(value.isEmpty ? nil : value)
        view.markerEnabled = enabled
    }

    final class MarkerView: NSView {
        var markerEnabled: Bool?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }
        override func isAccessibilityEnabled() -> Bool { markerEnabled ?? super.isAccessibilityEnabled() }
    }
}
