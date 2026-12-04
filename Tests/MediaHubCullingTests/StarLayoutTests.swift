import AppKit
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Fenêtre minimale : le choix actif se lit, et « Retirer le filtre » reste dans la fenêtre.
@MainActor
final class StarLayoutTests: XCTestCase {
    func testTheStarButtonAndTheClearControlFitTheMinimumWindow() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)

        let closed = try XCTUnwrap(marker("star-filter-button", in: view))
        XCTAssertEqual(closed.accessibilityLabel(), "Étoiles")
        XCTAssertNotNil(find(PhotoGridView.self, in: view).first, "la grille manque avant le filtre")
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)
        let before = view.fittingSize

        host.model.openKeywordList()
        host.model.applyNoteFilter(.unrated)
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)

        XCTAssertFalse(host.model.isKeywordListOpen)
        XCTAssertEqual(host.model.activeNoteFilter, .unrated)
        XCTAssertEqual(marker("star-filter-button", in: view)?.accessibilityLabel(), "Sans note")
        XCTAssertEqual(marker("star-filter-button", in: view)?.accessibilityValue() as? String, "actif")
        assertClearStaysInside(view)
        XCTAssertNotNil(find(PhotoGridView.self, in: view).first, "le filtre Sans note retire la grille")
        XCTAssertEqual(view.fittingSize, before)

        host.model.applyNoteFilter(.atLeast(5))
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        let active = try XCTUnwrap(marker("star-filter-button", in: view))
        XCTAssertEqual(active.accessibilityLabel(), "Au moins 5 étoiles")
        XCTAssertEqual(active.accessibilityValue() as? String, "actif")
        assertClearStaysInside(view)
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)

        host.model.clearNoteFilter()
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertNil(host.model.activeNoteFilter)
        XCTAssertEqual(marker("star-filter-button", in: view)?.accessibilityLabel(), "Étoiles")
        XCTAssertNotNil(find(PhotoGridView.self, in: view).first, "retirer le filtre ne rend pas la grille")
        window.orderOut(nil)
    }

    private func assertClearStaysInside(_ view: NSView, file: StaticString = #filePath, line: UInt = #line) {
        let clear = marker("note-filter-clear", in: view)
        XCTAssertNotNil(clear, "le retrait n'est pas accessible", file: file, line: line)
        guard let clear else { return }
        let content = view.convert(view.bounds, to: nil)
        let clearFrame = clear.convert(clear.bounds, to: nil)
        XCTAssertTrue(
            content.insetBy(dx: -1, dy: -1).contains(clearFrame),
            "le retrait sort de la fenêtre \(clearFrame)", file: file, line: line
        )
    }

    private func marker(_ name: String, in root: NSView) -> LayoutMarker.MarkerView? {
        var found: LayoutMarker.MarkerView?
        func walk(_ view: NSView) {
            if found != nil { return }
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found = marker
            }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }
}
