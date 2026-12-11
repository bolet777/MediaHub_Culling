import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

@MainActor
final class ContentSearchStatusLineLayoutTests: XCTestCase {
    func testV04720_StatusLineHeightAtMinimumWindow() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.model.validateContentSearch(description: "chien")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)

        let scene = StatusLineLayoutScene(model: host.model, size: NSSize(width: 1020, height: 640))
        defer { scene.close() }
        try await scene.settle()

        let line = try XCTUnwrap(scene.marker("content-search-status-line"))
        XCTAssertLessThanOrEqual(line.frame.height, 32)
        XCTAssertGreaterThanOrEqual(line.frame.height, 20)
    }

    func testV04721_WeakBannerHeightBounded() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.model.validateContentSearch(description: "test")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)

        let scene = StatusLineLayoutScene(model: host.model, size: NSSize(width: 1020, height: 640))
        defer { scene.close() }
        try await scene.settle()

        if let banner = scene.marker("content-search-weak-banner") {
            XCTAssertLessThanOrEqual(banner.frame.height, 56)
        }
        if let line = scene.marker("content-search-status-line") {
            XCTAssertLessThanOrEqual(line.frame.height, 32)
        }
    }

    func testV04722_NarrowWindowKeepsStatusLineAndChip() async throws {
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

        let scene = StatusLineLayoutScene(model: host.model, size: NSSize(width: 720, height: 640))
        defer { scene.close() }
        try await scene.settle()

        XCTAssertNotNil(scene.marker("content-search-chip"))
        XCTAssertNotNil(scene.marker("content-search-status-line"))
        let details = scene.marker("content-search-details") ?? scene.marker("content-search-status-line")
        XCTAssertNotNil(details)
        try scene.assertWindowTopStable()
    }
}

@MainActor
private final class StatusLineLayoutScene {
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

    func marker(_ name: String) -> NSView? {
        var found: NSView?
        func walk(_ node: NSView) {
            if found == nil, let m = node as? LayoutMarker.MarkerView, m.accessibilityIdentifier() == name { found = m }
            node.subviews.forEach(walk)
        }
        walk(view)
        return found
    }

    func assertWindowTopStable() throws {
        let content = try XCTUnwrap(window.contentView).frame
        let title = try XCTUnwrap(marker("header-title"))
        let titleFrame = title.convert(title.bounds, to: nil)
        XCTAssertGreaterThanOrEqual(content.maxY - titleFrame.maxY, TitleBarChrome.contentTopInset - 4)
    }
}