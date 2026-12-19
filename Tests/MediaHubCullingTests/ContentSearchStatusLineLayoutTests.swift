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
        host.model.selectedPhotoID = nil

        let scene = StatusLineLayoutScene(model: host.model, size: NSSize(width: 1020, height: 640))
        defer { scene.close() }
        try await scene.settle()

        if let banner = scene.marker("content-search-weak-banner") {
            XCTAssertGreaterThanOrEqual(banner.frame.height, 80, "la forme étroite place l'action sous le texte")
            XCTAssertLessThanOrEqual(banner.frame.height, 120, "le bandeau étroit reste borné à deux niveaux")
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

    /// Le repli étroit ne passe plus par un menu AppKit : ce menu, mesuré à
    /// chaque disposition, saccadait le défilement d'un résultat stabilisé.
    func testV057_StatusActionsAvoidPopupButton() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.model.validateContentSearch(description: "chien")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)

        let wide = try await StatusActionsHost(model: host.model, width: 640)
        defer { wide.close() }
        XCTAssertNotNil(wide.marker("content-search-status-line"))
        XCTAssertNotNil(wide.marker("content-search-details"))
        XCTAssertNil(wide.marker("content-search-details-menu"))
        XCTAssertFalse(wide.containsPopupButton)

        let narrow = try await StatusActionsHost(model: host.model, width: 24)
        defer { narrow.close() }
        XCTAssertNotNil(narrow.marker("content-search-details-menu"), "bounds \(narrow.view.bounds)")
        XCTAssertNil(narrow.marker("content-search-details"))
        XCTAssertFalse(narrow.containsPopupButton)
    }

    /// À largeur fixe, le repli compacte quand la rangée d'actions s'élargit.
    func testV057_StatusActionsSwitchToCompactWhenActionsGrow() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.model.validateContentSearch(description: "chien")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        host.model.applySemanticIndexingStatus(SemanticIndexingStatus(phase: .running(completed: 2, total: 40)))

        // Slice 079 : 360 → 520, le bouton « Enregistrer comme collection… » élargit la rangée de départ.
        let scene = try await StatusActionsHost(model: host.model, width: 520)
        defer { scene.close() }
        XCTAssertNotNil(scene.marker("content-search-details"))
        XCTAssertNil(scene.marker("content-search-details-menu"))
        XCTAssertNotNil(scene.marker("content-search-pause"))

        try await offerContentSearchRefresh(on: host.model)
        try await scene.settle()
        XCTAssertNotNil(scene.marker("content-search-details-menu"), "bounds \(scene.view.bounds)")
        XCTAssertNil(scene.marker("content-search-details"))
    }

    /// Même logique que le menu affiché après « Détails ▾ » : Détails et actions débordantes.
    func testV057_CompactOverflowMenuActionsReachModel() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.startSemanticIndexing()
        await host.waitUntil { host.model.semanticIndexingStatus.phase == .idle }
        host.model.validateContentSearch(description: "chien")
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
        try await offerContentSearchRefresh(on: host.model)
        XCTAssertTrue(host.model.contentSearchStatusLineModel?.actions.contains(.refresh) == true)

        XCTAssertFalse(host.model.contentSearchState.isContentSearchDetailsPresented)
        ContentSearchStatusLineActions.perform(.details, model: host.model)
        XCTAssertTrue(host.model.contentSearchState.isContentSearchDetailsPresented)

        host.model.contentSearchState.isContentSearchDetailsPresented = false
        ContentSearchStatusLineActions.perform(.refresh, model: host.model)
        XCTAssertNil(host.model.contentSearchNewlyAnalyzedPresentation)
    }

    private func offerContentSearchRefresh(on model: AppModel) async throws {
        try await Task.sleep(nanoseconds: 50_000_000)
        let frozen = try XCTUnwrap(model.contentSearchState.contentSearchFrozenCorpusToken)
        model.applySemanticIndexingStatus(SemanticIndexingStatus(phase: .running(completed: 3, total: 100)))
        model.contentSearchState.contentSearchRanking.recordCorpusToken(SemanticIndex.CorpusInvalidationToken(
            vectorSpaceID: frozen.vectorSpaceID,
            encodingEpoch: frozen.encodingEpoch,
            validCount: frozen.validCount + 5,
            maxUpdatedAt: frozen.maxUpdatedAt + 1
        ))
        model.contentSearchObserveCorpusChange(current: model.contentSearchState.contentSearchRanking.latestCorpusToken!)
        XCTAssertNotNil(model.contentSearchNewlyAnalyzedPresentation)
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
            styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered, defer: false
        )
        // Slice 096 : fenêtre titrée ordinaire, comme l'application (barre d'outils unifiée, titre visible).
        window.isReleasedWhenClosed = false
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
        walk(WindowChrome.root(of: view))
        return found
    }

    /// Slice 096 : le titre est celui de la fenêtre, et le contenu reste sous la barre d'outils.
    func assertWindowTopStable() throws {
        XCTAssertFalse(window.title.isEmpty, "le titre de la fenêtre est la bibliothèque")
        let header = try XCTUnwrap(marker("library-header"))
        XCTAssertLessThanOrEqual(header.convert(header.bounds, to: nil).maxY, window.contentLayoutRect.maxY + 1, "l'en-tête est sous la barre")
    }
}

@MainActor
private final class StatusActionsHost {
    let window: NSWindow
    let view: NSHostingView<ContentSearchStatusLine>

    init(model: AppModel, width: CGFloat) async throws {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 80),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        view = NSHostingView(rootView: ContentSearchStatusLine(
            model: model, includeOuterBanner: false, includeNominalRow: true, nominalOmitsClear: true
        ))
        view.sizingOptions = []
        window.contentView = view
        window.setContentSize(NSSize(width: width, height: 80))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 400_000_000)
        view.layoutSubtreeIfNeeded()
    }

    func close() { window.orderOut(nil) }

    func marker(_ name: String) -> NSView? {
        var found: NSView?
        func walk(_ node: NSView) {
            if found == nil, let marker = node as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found = marker
            }
            node.subviews.forEach(walk)
        }
        walk(WindowChrome.root(of: view))
        return found
    }

    var containsPopupButton: Bool {
        func walk(_ node: NSView) -> Bool {
            if node is NSPopUpButton { return true }
            let name = String(describing: type(of: node))
            if name.contains("Popup") { return true }
            return node.subviews.contains(where: walk)
        }
        return walk(view)
    }

    func settle() async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 400_000_000)
        view.layoutSubtreeIfNeeded()
    }

    func click(_ target: NSView) async throws {
        reveal(target)
        try await Task.sleep(nanoseconds: 50_000_000)
        view.layoutSubtreeIfNeeded()
        let point = target.convert(CGPoint(x: target.bounds.midX, y: target.bounds.midY), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        view.layoutSubtreeIfNeeded()
    }

    private func reveal(_ target: NSView) {
        target.scrollToVisible(target.bounds)
    }

    private func findAccessibleControl(labeled label: String) -> NSView? {
        for candidate in NSApp.windows {
            if let view = findAccessibleControl(labeled: label, in: candidate.contentView) { return view }
        }
        return findAccessibleControl(labeled: label, in: view)
    }

    private func findAccessibleControl(labeled label: String, in root: NSView?) -> NSView? {
        guard let root else { return nil }
        if root.accessibilityLabel() == label || root.accessibilityHelp() == label
            || root.toolTip == label {
            return root
        }
        if let field = root as? NSTextField, field.stringValue == label {
            return field.superview ?? field
        }
        if let button = root as? NSButton,
           button.title == label || button.attributedTitle.string == label {
            return button
        }
        for subview in root.subviews.reversed() {
            if let hit = findAccessibleControl(labeled: label, in: subview) { return hit }
        }
        return nil
    }
}