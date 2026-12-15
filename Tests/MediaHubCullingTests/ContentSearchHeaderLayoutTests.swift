import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

@MainActor
final class ContentSearchHeaderLayoutTests: XCTestCase {
    func testResultHeaderAccessibilityIncludesViewCoverageAndRefresh() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.model.validateContentSearch(description: "chien")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        try await host.waitUntil { host.model.contentSearchFrozenCorpusToken != nil }

        host.model.applySemanticIndexingStatus(SemanticIndexingStatus(phase: .running(completed: 3, total: 100)))
        let frozen = try XCTUnwrap(host.model.contentSearchFrozenCorpusToken)
        host.model.contentSearchLatestCorpusToken = SemanticIndex.CorpusInvalidationToken(
            vectorSpaceID: frozen.vectorSpaceID,
            encodingEpoch: frozen.encodingEpoch,
            validCount: frozen.validCount + 5,
            maxUpdatedAt: frozen.maxUpdatedAt + 1
        )
        host.model.contentSearchObserveCorpusChange(current: host.model.contentSearchLatestCorpusToken!)

        let label = host.model.contentSearchHeaderAccessibilityLabel()
        XCTAssertFalse(label.isEmpty, label)
        XCTAssertTrue(
            label.contains("plus proches") || label.contains("classées") || label.contains("Analyse"),
            label
        )
        XCTAssertNotNil(host.model.contentSearchNewlyAnalyzedPresentation)
        XCTAssertNotNil(host.model.contentSearchAnalysisProgressSuffix)
    }

    /// T043 — géométrie à 1 020 × 640 sous `AppWindowRoot` : haut de fenêtre et grille stables, repères présents.
    func testResultHeaderGeometryAtMinimumWindowWithCoverageAndRefresh() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.model.setFilterSearchMode(.content)
        host.model.setContentSearchDraftText("chien")
        host.model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        try await host.waitUntil { host.model.contentSearchFrozenCorpusToken != nil }

        host.model.applySemanticIndexingStatus(SemanticIndexingStatus(phase: .running(completed: 3, total: 100)))
        let frozen = try XCTUnwrap(host.model.contentSearchFrozenCorpusToken)
        host.model.contentSearchLatestCorpusToken = SemanticIndex.CorpusInvalidationToken(
            vectorSpaceID: frozen.vectorSpaceID,
            encodingEpoch: frozen.encodingEpoch,
            validCount: frozen.validCount + 5,
            maxUpdatedAt: frozen.maxUpdatedAt + 1
        )
        host.model.contentSearchObserveCorpusChange(current: host.model.contentSearchLatestCorpusToken!)
        host.model.selectedPhotoID = nil

        let scene = ContentSearchHeaderLayoutScene(model: host.model, size: NSSize(width: 1020, height: 640))
        defer { scene.close() }
        try await scene.settle()
        XCTAssertNotNil(scene.marker("content-search-header"))
        XCTAssertTrue(host.model.contentSearchStatusLineModel?.actions.contains(.refresh) == true)
        XCTAssertTrue(
            scene.marker("content-search-refresh") != nil || scene.marker("content-search-details-menu") != nil,
            "Actualiser doit rester directement visible ou dans le repli compact"
        )
        XCTAssertNotNil(scene.marker("content-search-status-line"))
        XCTAssertNotNil(scene.marker("content-search-limits-field"))
        XCTAssertNil(scene.marker("content-search-limits"))
        let header = try XCTUnwrap(scene.marker("content-search-header"))
        XCTAssertFalse((header.accessibilityLabel() ?? "").isEmpty)
        let grid = try XCTUnwrap(scene.find(PhotoGridView.self).first)
        let content = try XCTUnwrap(scene.window.contentView).frame
        let gridFrame = grid.convert(grid.bounds, to: nil)
        XCTAssertGreaterThanOrEqual(gridFrame.minY, content.minY - 2)
        XCTAssertLessThanOrEqual(gridFrame.maxY, content.maxY + 2)
        XCTAssertGreaterThanOrEqual(try scene.topGap("header-title"), TitleBarChrome.contentTopInset)
    }
}

@MainActor
private final class ContentSearchHeaderLayoutScene {
    let window: NSWindow
    let view: NSHostingView<AnyView>
    private var previousAppearance: NSAppearance?

    init(model: AppModel, size: NSSize) {
        _ = NSApplication.shared
        previousAppearance = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .darkAqua)
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .resizable, .closable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        view = NSHostingView(rootView: AnyView(AppWindowRoot(model: model)))
        window.contentView = view
        window.setContentSize(size)
    }

    func close() { window.orderOut(nil); NSApp.appearance = previousAppearance }

    func settle() async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        view.layoutSubtreeIfNeeded()
    }

    func marker(_ name: String) -> LayoutMarker.MarkerView? {
        var found: LayoutMarker.MarkerView?
        func walk(_ node: NSView) {
            if found == nil, let m = node as? LayoutMarker.MarkerView, m.accessibilityIdentifier() == name { found = m }
            node.subviews.forEach(walk)
        }
        walk(view)
        return found
    }

    func topGap(_ name: String) throws -> CGFloat {
        let content = try XCTUnwrap(window.contentView).frame
        let marker = try XCTUnwrap(marker(name))
        return content.maxY - marker.convert(marker.bounds, to: nil).maxY
    }

    func find<T: NSView>(_ type: T.Type) -> [T] {
        var found: [T] = []
        if let m = view as? T { found.append(m) }
        func walk(_ node: NSView) {
            if let m = node as? T { found.append(m) }
            node.subviews.forEach(walk)
        }
        walk(view)
        return found
    }
}