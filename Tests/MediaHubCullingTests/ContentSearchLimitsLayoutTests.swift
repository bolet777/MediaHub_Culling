#if !DEBUG
import XCTest

final class ContentSearchLimitsLayoutTests: XCTestCase {
    func testReleaseBuildPlaceholder() throws {
        throw XCTSkip("Caractérisation DEBUG uniquement (debugContentSearchInlineLimitsExpanded).")
    }
}
#else

import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Régression slice 042 (essai manuel 2026-12-09) : « Limites » déplié dans l'en-tête faisait exploser la
/// hauteur minimale exigée et vidait la fenêtre (même mécanisme que `KeywordLayoutTests`).
@MainActor
final class ContentSearchLimitsLayoutTests: XCTestCase {
    func testLimitsFieldDoesNotExpandResultHeaderStack() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        try await prepareResultHeader(host: host)
        let scene = LimitsLayoutScene(model: host.model, size: NSSize(width: 1020, height: 640))
        defer { scene.close() }
        try await scene.settle()
        XCTAssertNotNil(scene.marker("content-search-limits-field"))
        XCTAssertNil(scene.marker("content-search-limits"))
        let before = try scene.headerHeight()
        host.model.contentSearchState.isContentSearchLimitsPresented = true
        try await scene.settle()
        host.model.contentSearchState.isContentSearchLimitsPresented = false
        try await scene.settle()
        XCTAssertEqual(try scene.headerHeight(), before, accuracy: 1)
    }

    func testLimitsSheetOpenKeepsWindowGeometryStable() async throws {
        try await assertLimitsChrome(limitsSheet: true, detailsSheet: false)
    }

    func testLimitsSheetOpenThenClosedKeepsWindowGeometryStable() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        try await prepareResultHeader(host: host)
        let scene = LimitsLayoutScene(model: host.model, size: NSSize(width: 1020, height: 640))
        defer { scene.close() }
        try await scene.settle()
        let before = try scene.snapshot()
        host.model.contentSearchState.isContentSearchLimitsPresented = true
        try await scene.settle()
        host.model.contentSearchState.isContentSearchLimitsPresented = false
        try await scene.settle()
        try scene.assertStable(before: before, label: "Limites ouverte puis fermée")
        try scene.assertGridVisible(label: "Limites fermée")
    }

    func testDetailsSheetOpenKeepsWindowGeometryStable() async throws {
        try await assertLimitsChrome(limitsSheet: false, detailsSheet: true)
    }

    func testCombinedResultHeaderWithAnalysisRefreshAndLimitsSheet() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        try await prepareResultHeader(host: host)
        try await host.waitUntil { host.model.contentSearchState.contentSearchFrozenCorpusToken != nil }

        let frozen = try XCTUnwrap(host.model.contentSearchState.contentSearchFrozenCorpusToken)
        host.model.applySemanticIndexingStatus(SemanticIndexingStatus(phase: .running(completed: 12, total: 500)))
        host.model.contentSearchState.contentSearchRanking.recordCorpusToken(SemanticIndex.CorpusInvalidationToken(
            vectorSpaceID: frozen.vectorSpaceID,
            encodingEpoch: frozen.encodingEpoch,
            validCount: frozen.validCount + 3,
            maxUpdatedAt: frozen.maxUpdatedAt + 1
        ))
        host.model.contentSearchObserveCorpusChange(current: host.model.contentSearchState.contentSearchRanking.latestCorpusToken!)

        let scene = LimitsLayoutScene(model: host.model, size: NSSize(width: 1020, height: 640))
        defer { scene.close() }
        try await scene.settle()
        let before = try scene.snapshot()
        host.model.contentSearchState.isContentSearchLimitsPresented = true
        try await scene.settle()
        try scene.assertStable(before: before, label: "analyse + Actualiser + Limites")
        try scene.assertGridVisible(label: "combiné")
    }

    private func assertLimitsChrome(limitsSheet: Bool, detailsSheet: Bool) async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        try await prepareResultHeader(host: host)
        let scene = LimitsLayoutScene(model: host.model, size: NSSize(width: 1020, height: 640))
        defer { scene.close() }
        try await scene.settle()
        let before = try scene.snapshot()
        host.model.contentSearchState.isContentSearchLimitsPresented = limitsSheet
        host.model.contentSearchState.isContentSearchDetailsPresented = detailsSheet
        try await scene.settle()
        let label = limitsSheet ? "Limites ouverte" : "Détails ouverte"
        try scene.assertStable(before: before, label: label)
        try scene.assertGridVisible(label: label)
    }

    private func prepareResultHeader(host: SelectionTestHost) async throws {
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.model.setFilterSearchMode(.content)
        host.model.setContentSearchDraftText("chien")
        host.model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
    }
}

@MainActor
private final class LimitsLayoutScene {
    struct Snapshot { var minHeight: CGFloat; var headerTop: CGFloat }

    let window: NSWindow
    let view: NSHostingView<AnyView>
    private var previousAppearance: NSAppearance?

    init(model: AppModel, size: NSSize) {
        _ = NSApplication.shared
        previousAppearance = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .darkAqua)
        window = NSWindow(
            contentRect: NSRect(x: 100, y: 60, width: size.width, height: size.height),
            styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered, defer: false
        )
        // Slice 096 : fenêtre titrée ordinaire, comme l'application (barre d'outils unifiée, titre visible).
        window.isReleasedWhenClosed = false
        view = NSHostingView(rootView: AnyView(AppWindowRoot(model: model)))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(size)
    }

    func close() {
        window.orderOut(nil)
        NSApp.appearance = previousAppearance
    }

    func settle() async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 350_000_000)
        view.layoutSubtreeIfNeeded()
    }

    func marker(_ name: String) -> LayoutMarker.MarkerView? {
        var found: LayoutMarker.MarkerView?
        func walk(_ node: NSView) {
            if found == nil, let marker = node as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found = marker
            }
            node.subviews.forEach(walk)
        }
        walk(WindowChrome.root(of: view))
        return found
    }

    func frame(_ name: String) throws -> CGRect {
        let marker = try XCTUnwrap(marker(name), "\(name) introuvable")
        return marker.convert(marker.bounds, to: nil)
    }

    func headerHeight() throws -> CGFloat { try frame("library-header").height }

    func topGap(_ name: String) throws -> CGFloat {
        let content = try XCTUnwrap(window.contentView).frame
        return content.maxY - (try frame(name)).maxY
    }

    func snapshot() throws -> Snapshot {
        Snapshot(
            minHeight: window.contentMinSize.height,
            headerTop: try topGap("library-header")
        )
    }

    func assertStable(before: Snapshot, label: String) throws {
        let after = try snapshot()
        XCTAssertEqual(window.contentMinSize.height, before.minHeight, accuracy: 1, "hauteur minimale, \(label)")
        XCTAssertEqual(after.headerTop, before.headerTop, accuracy: 1, "en-tête déplacé, \(label)")
    }

    func assertGridVisible(label: String) throws {
        let grid = try XCTUnwrap(find(PhotoGridView.self, in: view).first, label)
        let content = try XCTUnwrap(window.contentView).frame
        let rect = grid.convert(grid.bounds, to: nil)
        XCTAssertGreaterThan(rect.width, 200, label)
        XCTAssertGreaterThan(rect.height, 80, label)
        XCTAssertGreaterThanOrEqual(rect.minY, content.minY - 2, label)
        XCTAssertLessThanOrEqual(rect.maxY, content.maxY + 2, label)
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }
}

#endif