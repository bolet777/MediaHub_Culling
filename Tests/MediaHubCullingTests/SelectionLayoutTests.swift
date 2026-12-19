import AppKit
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// La fenêtre minimale ne s'élargit pas quand le compteur, l'état mixte et le bandeau sont visibles.
/// Le rendu n'est pas vérifié.
@MainActor
final class SelectionLayoutTests: XCTestCase {
    private var host: SelectionTestHost!
    private var window: NSWindow!
    private var view: NSHostingView<AnyView>!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        view = nil
        host.close()
        host = nil
    }

    func testTheMinimumWindowHoldsTheCounterTheMixedStateAndTheResult() async throws {
        try host.select(Array(SelectionTestHost.paths.prefix(6)))
        host.model.decide(.reject)
        await host.waitUntil { self.host.model.groupActions.groupResult != nil }
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        view.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200, "le texte du groupe ne doit pas élargir la fenêtre")
        let labels = visibleText(in: view)
        XCTAssertTrue(labels.contains(GroupActionText.addMenu), "le menu d'ajout est dans la fenêtre : \(labels)")
        XCTAssertTrue(labels.contains { $0.contains("photo principale") }, "la principale est nommée : \(labels)")
        XCTAssertTrue(labels.contains { $0.hasSuffix("sélectionnée") }, "une autre photo est marquée sélectionnée : \(labels)")
        XCTAssertEqual(host.model.selectionCount, 6)
        XCTAssertTrue(host.model.groupActions.groupResult?.text.contains("rejetées") == true)
    }

    private func visibleText(in view: NSView) -> [String] {
        var labels: [String] = []
        if let field = view as? NSTextField, !field.stringValue.isEmpty { labels.append(field.stringValue) }
        if let label = view.accessibilityLabel(), !label.isEmpty { labels.append(label) }
        for subview in view.subviews { labels += visibleText(in: subview) }
        return labels
    }
}
