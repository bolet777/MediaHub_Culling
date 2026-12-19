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
/// (`AppWindowRoot`) et cliquent avec de vrais événements souris.
///
/// Slice 096 : « Contenu » est un segment de la barre d'outils native. La garde porte sur ce qui bougeait :
/// hauteur minimale exigée, haut de l'en-tête de contenu (où vit le panneau) et de la barre latérale, position du
/// champ dans la barre ; rien du contenu ne monte au-dessus de la barre. Éprouvée par le sabotage de l'ancien bug
/// (`fixedSize(vertical:)` remis sur le texte du panneau : échec, verification.md).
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
        var searchTop: CGFloat
    }

    let window: NSWindow
    let view: NSHostingView<AnyView>
    private let model: AppModel
    private let previousAppearance: NSAppearance?

    init(model: AppModel, size: NSSize) {
        _ = NSApplication.shared
        self.model = model
        previousAppearance = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .darkAqua)
        window = NSWindow(
            contentRect: NSRect(x: 100, y: 60, width: size.width, height: size.height),
            styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered, defer: false
        )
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
        try await Task.sleep(nanoseconds: 300_000_000)
        WindowChrome.root(of: view).layoutSubtreeIfNeeded()
    }

    func marker(_ name: String) -> LayoutMarker.MarkerView? { WindowChrome.marker(name, around: view) }

    /// Cadre en coordonnées de la fenêtre (origine en bas).
    func frame(_ name: String) throws -> NSRect {
        WindowChrome.frame(try XCTUnwrap(marker(name), "\(name) introuvable"))
    }

    /// Distance entre le haut de la fenêtre (barre comprise) et le haut du repère. Négative : hors de la fenêtre.
    func topGap(_ name: String) throws -> CGFloat {
        WindowChrome.root(of: view).bounds.maxY - (try frame(name)).maxY
    }

    func snapshot() throws -> Snapshot {
        Snapshot(
            minHeight: window.contentMinSize.height,
            headerTop: try topGap("library-header"),
            sidebarTop: try topGap("sidebar-name"),
            searchTop: try topGap("filter-search-field")
        )
    }

    /// Le haut ne bouge pas, la fenêtre n'exige pas plus de hauteur, tout reste dans la fenêtre, et rien du contenu ne
    /// monte au-dessus de la barre d'outils.
    func assertStable(before: Snapshot, label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let after = try snapshot()
        XCTAssertEqual(window.contentMinSize.height, before.minHeight, accuracy: 1, "hauteur minimale exigée, \(label)", file: file, line: line)
        XCTAssertEqual(after.headerTop, before.headerTop, accuracy: 1, "haut de l'en-tête déplacé, \(label)", file: file, line: line)
        XCTAssertEqual(after.sidebarTop, before.sidebarTop, accuracy: 1, "barre latérale déplacée, \(label)", file: file, line: line)
        XCTAssertEqual(after.searchTop, before.searchTop, accuracy: 1, "champ de la barre déplacé, \(label)", file: file, line: line)
        XCTAssertEqual(window.title, model.selectedLibrary?.name, "titre de la fenêtre, \(label)", file: file, line: line)
        for name in ["library-header", "search-mode-content", "filter-search-field", "sidebar-name"] {
            let control = try XCTUnwrap(marker(name), "\(name) introuvable, \(label)", file: file, line: line)
            XCTAssertTrue(WindowChrome.isInsideWindow(control), "\(name) hors de la fenêtre, \(label)", file: file, line: line)
        }
        for name in ["search-mode-content", "filter-search-field"] {
            XCTAssertTrue(WindowChrome.isInToolbar(try XCTUnwrap(marker(name))), "\(name) hors de la barre, \(label)", file: file, line: line)
        }
        // Le contenu reste sous la barre : l'ancien bug le faisait monter hors de la zone visible.
        XCTAssertLessThanOrEqual(
            try frame("library-header").maxY, window.contentLayoutRect.maxY + 1, "l'en-tête monte sous la barre, \(label)",
            file: file, line: line
        )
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
        guard let target = marker(name) else { return ClickResult(hit: false, description: "\(name) introuvable") }
        WindowChrome.click(target)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        return ClickResult(hit: true, description: "\(name) cliqué en \(WindowChrome.frame(target))")
    }
}
