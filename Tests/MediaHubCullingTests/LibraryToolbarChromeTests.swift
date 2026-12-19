import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 096 : la barre d'outils native, montée avec le chrome réel (`AppWindowRoot`) dans un `NSWindow` titré.
/// US1 (titre, sous-titre, ordre des commandes), US3 (visionneuse et comparaison : titre seul), US4 (⌘F),
/// US5 (fenêtre minimale). Écrits **rouges** sur le code d'avant (verification.md).
@MainActor
final class LibraryToolbarChromeTests: XCTestCase {
    private var host: SelectionTestHost!
    private var window: NSWindow?
    private var view: NSView!
    private var previousAppearance: NSAppearance?

    private static let controls = [
        "filter-search-field", "search-mode-name", "search-mode-content", "filters-button", "sort-button", "display-button",
    ]

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        host.model.selectedPhotoID = nil
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        if let previousAppearance { NSApp.appearance = previousAppearance }
        host?.close()
        host = nil
    }

    private var model: AppModel { host.model }
    private var libraryName: String { model.selectedLibrary?.name ?? "" }

    private func mount(_ size: NSSize) async throws -> NSWindow {
        _ = NSApplication.shared
        previousAppearance = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .darkAqua)
        let window = NSWindow(
            contentRect: NSRect(x: 80, y: 60, width: size.width, height: size.height),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: AnyView(AppWindowRoot(model: model)))
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(size)
        self.window = window
        view = hosting
        try await settle()
        return window
    }

    private func settle() async throws {
        view?.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        view.map { WindowChrome.root(of: $0).layoutSubtreeIfNeeded() }
    }

    private func marker(_ name: String) -> LayoutMarker.MarkerView? { WindowChrome.marker(name, around: view) }

    // MARK: - US1

    func testTheUnifiedToolbarShowsTheLibraryNameAndTheCounter() async throws {
        let window = try await mount(NSSize(width: 1280, height: 800))
        let toolbar = try XCTUnwrap(window.toolbar, "pas de barre d'outils")
        XCTAssertTrue(toolbar.isVisible, "la barre est visible")
        XCTAssertEqual(window.titleVisibility, .visible, "le titre est montré")
        XCTAssertFalse(libraryName.isEmpty)
        XCTAssertEqual(window.title, libraryName, "titre = nom de la bibliothèque")
        XCTAssertEqual(window.subtitle, "8 photos", "sous-titre = compteur")
        XCTAssertTrue(
            toolbar.items.contains { $0.itemIdentifier.rawValue.contains("toggleSidebar") },
            "le bouton natif de la barre latérale : \(WindowChrome.describeToolbar(of: window))"
        )
        XCTAssertNil(marker("header-title"), "plus de ligne de titre dans le contenu")
        XCTAssertNil(marker("header-counter"), "plus de compteur dans le contenu")

        model.setFilterSearchText("e.jpg")
        try await settle()
        XCTAssertEqual(window.subtitle, "1 photo sur 8", "le sous-titre suit le filtre")
    }

    func testTheToolbarHoldsSearchModeFiltersSortAndDisplayInThatOrder() async throws {
        let window = try await mount(NSSize(width: 1280, height: 800))
        let context = WindowChrome.describeToolbar(of: window)
        var frames: [CGRect] = []
        for name in Self.controls {
            let control = try XCTUnwrap(marker(name), "\(name) absent de la barre : \(context)")
            XCTAssertTrue(WindowChrome.isInToolbar(control), "\(name) hors de la bande de la barre : \(WindowChrome.frame(control))")
            XCTAssertTrue(WindowChrome.isInsideWindow(control), "\(name) sort de la fenêtre")
            frames.append(WindowChrome.frame(control))
        }
        for index in 1 ..< frames.count {
            XCTAssertGreaterThanOrEqual(
                frames[index].minX, frames[index - 1].maxX - 1,
                "\(Self.controls[index]) est à droite de \(Self.controls[index - 1])"
            )
            XCTAssertEqual(frames[index].midY, frames[0].midY, accuracy: 3, "\(Self.controls[index]) sur la ligne de la recherche")
        }
        XCTAssertGreaterThan(frames[0].width, 150, "la recherche reste utilisable")
        XCTAssertEqual(marker("filters-button")?.accessibilityLabel(), "Filtres")
        XCTAssertEqual(marker("sort-button")?.accessibilityLabel(), "Trier")
        XCTAssertEqual(marker("sort-button")?.accessibilityValue() as? String, "Croissant")
        XCTAssertEqual(marker("display-button")?.accessibilityLabel(), "Affichage")
        XCTAssertEqual(marker("display-button")?.accessibilityValue() as? String, "Vignettes")

        // Les pastilles restent dans le contenu, sous la barre.
        model.toggleDecisionFilter(.keep)
        try await settle()
        let chip = try XCTUnwrap(marker("filter-chip"))
        XCTAssertFalse(WindowChrome.isInToolbar(chip), "la pastille est sous la barre, dans le contenu")
        XCTAssertLessThanOrEqual(WindowChrome.frame(chip).maxY, window.contentLayoutRect.maxY + 1)
        let save = try XCTUnwrap(marker("save-smart-collection"), "Collection intelligente… est offerte")
        XCTAssertFalse(WindowChrome.isInToolbar(save), "Collection intelligente… est dans le contenu (D3)")
        XCTAssertEqual(WindowChrome.frame(save).midY, WindowChrome.frame(chip).midY, accuracy: 4, "sur la rangée des pastilles")
    }

    /// US5 : fenêtre minimale. La recherche reste dans la barre, utilisable ; rien ne sort de la fenêtre. Une commande
    /// qui ne tient pas passe dans le menu » du système (son marqueur n'est alors plus dans la barre).
    func testAtTheMinimumWindowTheToolbarStaysInsideAndKeepsAUsableSearch() async throws {
        let window = try await mount(NSSize(width: 1020, height: 640))
        let search = try XCTUnwrap(marker("filter-search-field"), WindowChrome.describeToolbar(of: window))
        XCTAssertTrue(WindowChrome.isInToolbar(search))
        XCTAssertGreaterThanOrEqual(WindowChrome.frame(search).width, 150, "la recherche garde 150 pt")
        for name in Self.controls {
            for control in WindowChrome.markers(name, around: view) where control.window != nil && !control.isHiddenOrHasHiddenAncestor {
                XCTAssertTrue(WindowChrome.isInsideWindow(control), "\(name) sort de la fenêtre à 1 020 pt : \(WindowChrome.frame(control))")
            }
        }
        XCTAssertEqual(window.title, libraryName)
    }

    // MARK: - US3

    func testTheViewerAndTheComparisonKeepOnlyTheTitle() async throws {
        let window = try await mount(NSSize(width: 1280, height: 800))
        try host.select(["2024/03/a.jpg"])
        model.openViewer()
        try await settle()
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        assertTitleOnly(window, "visionneuse")

        model.closeViewer()
        try await settle()
        XCTAssertEqual(window.subtitle, "8 photos", "retour à la grille : le sous-titre revient")
        XCTAssertNotNil(marker("filters-button"), "retour à la grille : les commandes reviennent")

        try host.select(["2024/03/a.jpg"])
        model.markOrCompare()
        try host.select(["2024/03/b.jpg"])
        model.markOrCompare()
        try await settle()
        XCTAssertTrue(model.viewerSession.isComparing)
        assertTitleOnly(window, "comparaison")
        model.closeComparison()
        try await settle()
        XCTAssertNotNil(marker("filter-search-field"))
    }

    private func assertTitleOnly(_ window: NSWindow, _ context: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(window.title, libraryName, "\(context) : le titre reste", file: file, line: line)
        XCTAssertEqual(window.subtitle, "", "\(context) : pas de sous-titre", file: file, line: line)
        for name in Self.controls {
            XCTAssertTrue(WindowChrome.markers(name, around: view).isEmpty, "\(context) : \(name) ne doit pas être dans la barre", file: file, line: line)
        }
    }

    // MARK: - US4

    func testCommandFGivesTheKeyboardToTheToolbarSearchField() async throws {
        let window = try await mount(NSSize(width: 1280, height: 800))
        XCTAssertEqual(L10n.text("AppShellText.findMenu"), "Rechercher…")
        XCTAssertTrue(model.canFocusSearchField, "⌘F est actif dans la grille")
        model.openFilterPanel()
        model.toggleDraftDecision(.keep)

        model.filterBar.requestSearchFocus()
        try await settle()
        XCTAssertTrue(model.filterBar.isFilterSearchFocused, "le champ a le clavier")
        let editor = window.firstResponder as? NSTextView
        let field = editor?.delegate as? NSTextField
        XCTAssertNotNil(field, "le premier répondeur est le champ : \(String(describing: window.firstResponder))")
        if let field { XCTAssertTrue(WindowChrome.isInToolbar(field), "le champ est celui de la barre") }
        XCTAssertFalse(model.isFilterPanelOpen, "entrer dans le champ abandonne le brouillon")
        XCTAssertTrue(model.filterBar.filters.decisions.isEmpty)

        model.leaveFilterSearch()
        try host.select(["2024/03/a.jpg"])
        model.openViewer()
        try await settle()
        XCTAssertFalse(model.canFocusSearchField, "⌘F est grisé dans la visionneuse")
        model.closeViewer()

        AppLanguage.apply(.en)
        XCTAssertEqual(L10n.text("AppShellText.findMenu"), "Find…")
    }

    // MARK: - Largeur du champ

    /// Le champ prend la place libre entre le titre et les boutons, de 220 à 560 pt. Quand la fenêtre rétrécit, il
    /// rétrécit d'abord : aucun bouton ne passe dans », et le titre reste entier. Revenir à une largeur redonne la
    /// même mise en page (un bouton passé un instant dans » ne doit pas y rester). Fenêtre de l'application : un
    /// `NSHostingController` et le contenu sous la barre, comme une scène `WindowGroup`.
    func testTheSearchFieldTakesTheFreeSpaceAndShrinksBeforeAnyButtonLeaves() async throws {
        _ = NSApplication.shared
        previousAppearance = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .darkAqua)
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-toolbar-width-\(UUID().uuidString)")
        let folder = support.appendingPathComponent("Photos de famille")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let library = try TemporaryLibrary(emptyFolder: folder)
        for index in 0 ..< 3 { try library.addImage("p/\(index).jpg", shade: 0.2 + Double(index) * 0.2) }
        let preferences = "culling-toolbar-width-\(UUID().uuidString)"
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"), cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        defer {
            model.shutDown()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferences)
        }
        await model.start()?.value
        await model.add(folder: folder)
        let deadline = Date().addingTimeInterval(8)
        while !(model.photos.count == 3 && model.libraryRun.activeRun == nil), Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        let screen = NSScreen.screens.max { $0.visibleFrame.width < $1.visibleFrame.width } ?? NSScreen.main!
        let window = NSWindow(
            contentRect: NSRect(x: screen.visibleFrame.minX, y: screen.visibleFrame.minY, width: 1020, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: AnyView(AppWindowRoot(model: model)))
        window.makeKeyAndOrderFront(nil)
        self.window = window

        func measure(_ width: CGFloat) async throws -> CGFloat {
            window.setFrame(NSRect(origin: window.frame.origin, size: NSSize(width: width, height: window.frame.height)), display: true)
            for _ in 0 ..< 4 {
                window.layoutIfNeeded()
                window.displayIfNeeded()
                try await Task.sleep(nanoseconds: 150_000_000)
            }
            let context = "\(Int(width)) pt : \(WindowChrome.describeToolbar(of: window))"
            let root = try XCTUnwrap(window.contentView?.superview)
            let field = try XCTUnwrap(WindowChrome.marker("filter-search-field", around: root), context).frame(in: window)
            let mode = try XCTUnwrap(WindowChrome.marker("search-mode-name", around: root), context).frame(in: window)
            let visible = Set((window.toolbar?.visibleItems ?? []).map(ObjectIdentifier.init))
            let hidden = (window.toolbar?.items ?? []).filter { $0.view != nil && !visible.contains(ObjectIdentifier($0)) }
            XCTAssertTrue(hidden.isEmpty, "aucun bouton dans » à \(context)")
            XCTAssertGreaterThanOrEqual(field.width, ToolbarSearchFieldWidth.minimum - 0.5, context)
            XCTAssertLessThanOrEqual(field.width, ToolbarSearchFieldWidth.maximum + 0.5, context)
            XCTAssertEqual(mode.minX - field.maxX, 8, accuracy: 2, "le champ reste collé à Nom/Contenu à \(context)")
            let title = try XCTUnwrap(Self.titleField(window.title, in: root), "titre absent à \(context)")
            let shown = title.frame.width
            let needed = title.cell?.cellSize.width ?? 0
            XCTAssertGreaterThanOrEqual(shown + 0.5, needed, "titre tronqué à \(context)")
            XCTAssertGreaterThan(field.minX, title.frame(in: window).minX + needed, "le champ ne couvre pas le titre à \(context)")
            return field.width
        }

        let narrow = try await measure(1020)
        XCTAssertGreaterThan(narrow, ToolbarSearchFieldWidth.minimum, "à 1 020 pt, la place libre élargit déjà le champ")
        let medium = try await measure(1280)
        XCTAssertGreaterThan(medium, narrow, "le champ s'élargit avec la fenêtre")
        if screen.visibleFrame.width >= 1600 {
            let wide = try await measure(1600)
            XCTAssertEqual(wide, ToolbarSearchFieldWidth.maximum, accuracy: 0.5, "plafond sur une fenêtre large")
        }
        let back = try await measure(1020)
        XCTAssertEqual(back, narrow, accuracy: 1, "revenir à 1 020 pt redonne la même largeur")
    }

    private static func titleField(_ value: String, in root: NSView) -> NSTextField? {
        if let field = root as? NSTextField, !field.isEditable, field.stringValue == value { return field }
        for subview in root.subviews {
            if let found = titleField(value, in: subview) { return found }
        }
        return nil
    }
}

private extension NSView {
    func frame(in window: NSWindow) -> CGRect { convert(bounds, to: nil) }
}
