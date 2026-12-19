import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Régression (slice 042, essai manuel du 2026-12-09) : un clic sur « Contenu » faisait monter toute la fenêtre
/// (barre latérale, en-tête, inspecteur) hors de la zone visible, et ne revenait pas.
///
/// **Cause** : `ContentSearchStatePanel` posait son texte avec `.fixedSize(horizontal: false, vertical: true)` dans
/// l'en-tête de la colonne centrale, de largeur flexible. SwiftUI mesure alors le texte à une largeur minuscule ; la
/// hauteur minimale de la racine dépassait celle de la fenêtre et `NSHostingView` décalait tout vers le haut. Les
/// textes de `KeywordLayoutTests` avaient déjà la même cause. Ces tests montent la racine **réelle**
/// (`AppWindowRoot` : `TitleBarSpace`, `safeAreaInset`, barre de titre fondue, `fullSizeContentView`) et cliquent
/// avec de vrais événements souris ; l'ancien `ContentSearchLayoutTests` n'utilisait qu'une fenêtre titrée ordinaire
/// et ne comparait aucune position.
@MainActor
final class ContentSearchChromeTests: XCTestCase {
    private static let presentations: [ContentSearchPanelPresentation] = [
        .noModel,
        .verifying,
        .damaged,
        .importing(step: ContentSearchText.Import.copy, progress: nil),
        .importing(step: ContentSearchText.Import.copy, progress: 0.4),
        .importFailed(ContentSearchText.importRefusalMessage(.pairingMismatch)),
        .analyzePlaceholder,
        .analysisWaitingForExploration(photosFound: "12 329 photos trouvées"),
        .analysisRunning(done: "1 200", total: "12 345"),
        .nothingInView,
        .tooLarge,
        .offline,
    ]

    func testClickingContentKeepsTheTopOfTheWindowVisibleAtLaunchSize() async throws {
        try await assertClickingContent(size: NSSize(width: 1428, height: 876), selectFirstPhoto: false)
    }

    func testClickingContentKeepsTheTopOfTheWindowVisibleAtMinimumSize() async throws {
        try await assertClickingContent(size: NSSize(width: 1020, height: 640), selectFirstPhoto: false)
    }

    func testClickingContentWithTheInspectorOpenKeepsTheTopVisible() async throws {
        try await assertClickingContent(size: NSSize(width: 1428, height: 876), selectFirstPhoto: true)
    }

    private func assertClickingContent(size: NSSize, selectFirstPhoto: Bool) async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        if selectFirstPhoto { try host.select(["2024/03/a.jpg"]) }

        let scene = Scene(model: host.model, size: size)
        defer { scene.close() }
        try await scene.settle()

        let before = try scene.snapshot()
        XCTAssertNil(host.model.contentSearchState.contentSearchPanelPresentation)

        let clicked = scene.click("search-mode-content")
        XCTAssertTrue(clicked.hit, clicked.description)
        await host.waitUntil { host.model.filterBar.filterSearchMode == .content }
        try await scene.settle()
        XCTAssertNotNil(host.model.contentSearchState.contentSearchPanelPresentation, "le panneau d'état doit s'afficher")
        try scene.assertStable(before: before, label: "après le clic sur Contenu, panneau \(String(describing: host.model.contentSearchState.contentSearchPanelPresentation))")

        for presentation in Self.presentations {
            host.model.contentSearchState.testingSetPanelPresentation(presentation)
            try await scene.settle()
            try scene.assertStable(before: before, label: "panneau \(presentation)")
            try scene.assertPanelNotTruncated(model: host.model, presentation: presentation)
        }

        host.model.contentSearchState.testingSetPanelPresentation(nil)
        try await scene.settle()
        try scene.assertStable(before: before, label: "panneau retiré")
    }
}

@MainActor
private final class Scene {
    struct Snapshot {
        var minHeight: CGFloat
        var headerTop: CGFloat
        var sidebarTop: CGFloat
        var titleTop: CGFloat
    }

    let window: NSWindow
    let view: NSHostingView<AnyView>
    private let previousAppearance: NSAppearance?
    private static let names = ["library-header", "header-title", "search-mode-content", "filter-search-field", "sidebar-name"]

    init(model: AppModel, size: NSSize) {
        _ = NSApplication.shared
        previousAppearance = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .darkAqua)
        window = NSWindow(
            contentRect: NSRect(x: 100, y: 60, width: size.width, height: size.height),
            styleMask: [.titled, .resizable, .closable, .fullSizeContentView], backing: .buffered, defer: false
        )
        // Mêmes attributs que `TitleBarSpace` et `.windowStyle(.hiddenTitleBar)` dans l'application.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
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
        try await Task.sleep(nanoseconds: 300_000_000)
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
        walk(view)
        return found
    }

    /// Cadre en coordonnées de la fenêtre (origine en bas).
    func frame(_ name: String) throws -> NSRect {
        let marker = try XCTUnwrap(marker(name), "\(name) introuvable")
        return marker.convert(marker.bounds, to: nil)
    }

    /// Distance entre le haut du contenu de la fenêtre et le haut du repère. Négative : hors de la fenêtre.
    func topGap(_ name: String) throws -> CGFloat {
        let content = try XCTUnwrap(window.contentView).frame
        return content.maxY - (try frame(name)).maxY
    }

    func snapshot() throws -> Snapshot {
        Snapshot(
            minHeight: window.contentMinSize.height,
            headerTop: try topGap("library-header"),
            sidebarTop: try topGap("sidebar-name"),
            titleTop: try topGap("header-title")
        )
    }

    /// Le haut ne bouge pas, la fenêtre n'exige pas plus de hauteur, et tout reste dans la fenêtre.
    func assertStable(before: Snapshot, label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let content = try XCTUnwrap(window.contentView).frame
        let after = try snapshot()
        XCTAssertEqual(window.contentMinSize.height, before.minHeight, accuracy: 1, "hauteur minimale exigée, \(label)", file: file, line: line)
        XCTAssertEqual(after.headerTop, before.headerTop, accuracy: 1, "haut de l'en-tête déplacé, \(label)", file: file, line: line)
        XCTAssertEqual(after.titleTop, before.titleTop, accuracy: 1, "titre déplacé, \(label)", file: file, line: line)
        XCTAssertEqual(after.sidebarTop, before.sidebarTop, accuracy: 1, "barre latérale déplacée, \(label)", file: file, line: line)
        for name in ["header-title", "search-mode-content", "filter-search-field", "sidebar-name"] {
            let rect = try frame(name)
            XCTAssertGreaterThanOrEqual(rect.minY, content.minY - 1, "\(name) sous la fenêtre, \(label)", file: file, line: line)
            XCTAssertLessThanOrEqual(rect.maxY, content.maxY + 1, "\(name) au-dessus de la fenêtre, \(label)", file: file, line: line)
        }
        // La bande des boutons de fenêtre reste libre : rien d'applicatif dans ses 28 premiers points.
        XCTAssertGreaterThanOrEqual(try topGap("header-title"), TitleBarChrome.contentTopInset, "titre dans la bande des boutons, \(label)", file: file, line: line)
    }

    /// Le panneau a la hauteur de son contenu à sa largeur : le texte n'est pas coupé faute de `fixedSize`.
    func assertPanelNotTruncated(
        model: AppModel, presentation: ContentSearchPanelPresentation, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let rect = try frame("content-search-state-panel")
        let probe = NSHostingView(
            rootView: ContentSearchStatePanel(model: model, presentation: presentation).frame(width: rect.width)
        )
        let ideal = probe.fittingSize.height
        XCTAssertEqual(rect.height, ideal, accuracy: 2, "panneau coupé, \(presentation)", file: file, line: line)
    }

    struct ClickResult { var hit: Bool; var description: String }

    /// Clic réel (`NSEvent` remis à la fenêtre) au centre du repère.
    func click(_ name: String) -> ClickResult {
        guard let rect = try? frame(name) else { return ClickResult(hit: false, description: "\(name) introuvable") }
        let point = NSPoint(x: rect.midX, y: rect.midY)
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            )
        }
        guard let down = event(.leftMouseDown), let up = event(.leftMouseUp) else {
            return ClickResult(hit: false, description: "événement impossible")
        }
        window.sendEvent(down)
        window.sendEvent(up)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        return ClickResult(hit: true, description: "\(name) cliqué en \(point)")
    }
}
