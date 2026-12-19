import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

@MainActor
final class ContentSearchLayoutTests: XCTestCase {
    func testContentSearchChromeAtMinimumWindowSize() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.setFilterSearchMode(.content)
        host.model.setContentSearchDraftText("paysage")
        host.model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)

        let size = NSSize(width: 1020, height: 640)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(
            rootView: AnyView(LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640))
        )
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(size)
        try await settle(view)

        // Slice 096 : Nom et Contenu sont le contrôle segmenté de la barre, visible à la fenêtre minimale.
        for name in ["search-mode-name", "search-mode-content"] {
            let segment = try XCTUnwrap(marker(name, in: view), name)
            XCTAssertTrue(WindowChrome.isInToolbar(segment), "\(name) est dans la barre")
            XCTAssertTrue(WindowChrome.isInsideWindow(segment), "\(name) reste dans la fenêtre à 1 020 pt")
        }
        XCTAssertNotNil(marker("content-search-chip", in: view))
        let header = try XCTUnwrap(marker("content-search-header", in: view))
        XCTAssertFalse((header.accessibilityLabel() ?? "").isEmpty)
        XCTAssertNotNil(marker("content-search-limits-field", in: view))
        XCTAssertNil(marker("content-search-limits", in: view))
        window.orderOut(nil)
    }

    func testV04723_LimitsFieldOnlyInContentMode() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.setFilterSearchMode(.content)
        let size = NSSize(width: 1020, height: 640)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(
            rootView: AnyView(LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640))
        )
        window.contentView = view
        window.setContentSize(size)
        try await settle(view)
        XCTAssertNotNil(marker("content-search-limits-field", in: view))

        host.model.setFilterSearchMode(.name)
        try await settle(view)
        XCTAssertNil(marker("content-search-limits-field", in: view))
        window.orderOut(nil)
    }

    func testContentSearchStatePanelsAtMinimumWindow() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        host.model.setFilterSearchMode(.content)

        let cases: [(ContentSearchModelAvailability, String?, ContentSearchPanelPresentation?)] = [
            (.absent, nil, .noModel),
            (.verifying, nil, .verifying),
            (.invalid(notice: .replacementDamaged), nil, .damaged),
            (.importing(step: ContentSearchText.Import.copy), nil, .importing(step: ContentSearchText.Import.copy, progress: nil)),
        ]
        for (availability, failure, expected) in cases {
            host.model.applyContentSearchModelAvailability(availability)
            host.model.semanticModel.setImportFailure(failure)
            host.model.refreshContentSearchPanelPresentation()
            if let expected {
                XCTAssertEqual(host.model.contentSearchState.contentSearchPanelPresentation, expected)
            }
            let size = NSSize(width: 1020, height: 640)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .resizable], backing: .buffered, defer: false
            )
            let view = NSHostingView(
                rootView: AnyView(LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640))
            )
            window.contentView = view
            window.setContentSize(size)
            try await settle(view)
            XCTAssertNotNil(marker("content-search-state-panel", in: view), "\(availability)")
            _ = try XCTUnwrap(marker("content-search-state-panel", in: view), "\(availability)")
            window.orderOut(nil)
        }
    }

    func testDetailsRowsAlignWithCoverage() async throws {
        let coverage = CoverageReport(
            entriesInView: 5,
            eligible: 2,
            shown: 2,
            ineligible: [.pending: 1, .stale: 1, .coupleMemberWithoutOwnVector: 1]
        )
        XCTAssertTrue(coverage.satisfiesInvariant)
        XCTAssertEqual(ContentSearchDetailsFormatting.displayedIneligibleSum(coverage: coverage), 3)
        let rows = ContentSearchDetailsFormatting.rows(coverage: coverage)
        XCTAssertEqual(rows.count, 3)
    }

    func testImportFailurePanelShowsReadableRefusal() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        host.model.setFilterSearchMode(.content)
        host.model.applyContentSearchModelAvailability(.absent)
        host.model.semanticModel.setImportFailure(ContentSearchText.importRefusalMessage(.pairingMismatch))
        host.model.refreshContentSearchPanelPresentation()
        XCTAssertEqual(
            host.model.contentSearchState.contentSearchPanelPresentation,
            .importFailed(ContentSearchText.importRefusalMessage(.pairingMismatch))
        )
    }

    private func settle(_ view: NSView) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        view.layoutSubtreeIfNeeded()
    }

    private func assertInside(_ child: NSView, _ root: NSView, _ label: String) {
        let childFrame = child.convert(child.bounds, to: root)
        XCTAssertTrue(root.bounds.insetBy(dx: -2, dy: -2).contains(childFrame), "\(label) hors fenêtre")
    }

    private func marker(_ name: String, in root: NSView) -> LayoutMarker.MarkerView? {
        var found: LayoutMarker.MarkerView?
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found = marker
            }
            view.subviews.forEach(walk)
        }
        // Slice 096 : les commandes sont dans la barre d'outils, hors de `contentView` : la recherche part du cadre.
        walk(WindowChrome.root(of: root))
        return found
    }
}