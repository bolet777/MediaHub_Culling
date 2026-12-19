import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Disposition de la vraie `LibraryWindow` avec l'arbre des périodes, la barre d'une période et le message d'une
/// période vide (slice 007, T023), à la lumière de la régression de la slice 003 : un texte multiligne posé avec
/// `.fixedSize(horizontal: false, vertical: true)` dans un conteneur de largeur flexible faisait passer la taille
/// minimale de la fenêtre de 640 à plus de 2 200 points. Ces tests montent la fenêtre entière hors écran
/// (1020 × 640, minimale) et comparent la géométrie avant, pendant et après.
///
/// Ils prouvent la géométrie de la hiérarchie de vues, **pas le rendu graphique** : ni la troncature d'une ligne
/// (une `Text` SwiftUI n'a pas de vue AppKit à mesurer), ni la surbrillance, ni la séparation des zones de clic
/// du chevron et du texte (l'arbre d'accessibilité de la fenêtre hors écran est vide). Ces trois points sont des
/// contrôles **manuels** de `quickstart.md`. Aucune touche système.
@MainActor
final class PeriodLayoutTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var expectedPhotos = PeriodLibraryFixtures.photoCount
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow!
    private var host: NSHostingView<AnyView>!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-period-layout-\(UUID().uuidString)")
        preferencesName = "culling-test-period-layout-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-period-layout")
    }

    override func tearDown() async throws {
        model?.shutDown()
        window?.orderOut(nil)
        window = nil
        host = nil
        model = nil
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Montage

    private func mount(folders: FolderAccessing = OpenFolderAccess()) async {
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: folders, preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == self.expectedPhotos && self.model.libraryRun.activeRun == nil }
        await waitUntil { self.model.libraryRun.keywordIndexing == .idle && self.model.libraryRun.discovery == .idle }
        mountWindow()
        await settle()
    }

    private func mountWindow() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    // MARK: - Géométrie (même mesure que CollectionLayoutTests)

    struct Geometry: Equatable {
        var fitting: CGSize
        var content: CGRect
        var split: CGRect
        var sidebar: CGRect
        var grid: CGRect
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func measure() -> Geometry? {
        host.layoutSubtreeIfNeeded()
        guard let split = find(NSSplitView.self, in: host).first,
              let sidebar = split.arrangedSubviews.first
        else { return nil }
        let grid = find(PhotoGridView.self, in: host).first.map(frame) ?? .zero
        return Geometry(fitting: host.fittingSize, content: frame(host), split: frame(split), sidebar: frame(sidebar), grid: grid)
    }

    @discardableResult
    private func settle() async -> Geometry {
        var last = measure()
        var stable = 0
        let deadline = Date().addingTimeInterval(5)
        while stable < 3, Date() < deadline {
            try? await Task.sleep(nanoseconds: 60_000_000)
            let current = measure()
            stable = current == last ? stable + 1 : 0
            last = current
        }
        return last ?? Geometry(fitting: .zero, content: .zero, split: .zero, sidebar: .zero, grid: .zero)
    }

    private func assertLayoutIsStable(
        _ now: Geometry, against reference: Geometry, _ context: String, checksGrid: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(now.fitting, reference.fitting, "\(context) : la taille minimale de la fenêtre a changé", file: file, line: line)
        XCTAssertLessThanOrEqual(now.fitting.height, 640, "\(context) : la fenêtre exigerait plus de 640 pt de haut", file: file, line: line)
        XCTAssertLessThanOrEqual(now.fitting.width, 1020, "\(context) : la fenêtre exigerait plus de 1020 pt de large", file: file, line: line)
        XCTAssertEqual(now.content, reference.content, "\(context) : le contenu a bougé", file: file, line: line)
        XCTAssertEqual(now.split, now.content, "\(context) : le split view doit occuper exactement la fenêtre", file: file, line: line)
        XCTAssertEqual(now.sidebar, reference.sidebar, "\(context) : la barre latérale a changé de dimensions ou de place", file: file, line: line)
        guard checksGrid else { return }
        XCTAssertEqual(now.grid.minX, reference.grid.minX, accuracy: 0.5, "\(context) : colonne centrale déplacée", file: file, line: line)
        XCTAssertEqual(now.grid.width, reference.grid.width, accuracy: 0.5, "\(context) : colonne centrale élargie ou rétrécie", file: file, line: line)
        XCTAssertGreaterThanOrEqual(now.grid.minY, now.content.minY - 0.5, "\(context) : grille sortie de la fenêtre (bas)", file: file, line: line)
        XCTAssertLessThanOrEqual(now.grid.maxY, now.content.maxY + 0.5, "\(context) : grille sortie de la fenêtre (haut coupé)", file: file, line: line)
    }

    // MARK: - Aides

    private static let years = 1990 ..< 2030

    /// Quarante années, chacune avec deux mois, un fichier « sans mois », et trois fichiers hors structure.
    private func addFortyYears() throws {
        for year in Self.years {
            for path in ["\(year)/01/a.jpg", "\(year)/12/b.jpg", "\(year)/c.jpg"] {
                try library.addImage(path, format: .jpeg, width: 16, height: 12)
            }
        }
        for path in ["vrac-1.jpg", "vrac-2.jpg", "Archive/vieux.jpg"] { try library.addImage(path, format: .jpeg, width: 16, height: 12) }
        expectedPhotos = Self.years.count * 3 + 3
    }

    /// Hauteur du contenu défilant de la barre latérale : prouve que l'arbre est **rendu** (ses lignes allongent la
    /// zone qui défile), sans prétendre à son apparence.
    private func sidebarScrollHeight() -> CGFloat {
        host.layoutSubtreeIfNeeded()
        return find(NSScrollView.self, in: host).filter { frame($0).maxX < 320 }.map { $0.documentView?.frame.height ?? 0 }.max() ?? 0
    }

    private func sidebarScrollView() -> NSScrollView? {
        find(NSScrollView.self, in: host).first { frame($0).maxX < 320 }
    }

    // MARK: - L'arbre

    func testFortyYearsFoldedAndExpandedKeepTheMinimumSizeAndTheSidebarScrolls() async throws {
        try addFortyYears()
        await mount()
        let reference = try XCTUnwrap(measure())
        XCTAssertEqual(model.periodTree.index.years.count, 40)
        assertLayoutIsStable(await settle(), against: reference, "quarante années repliées")
        let folded = sidebarScrollHeight()
        XCTAssertGreaterThan(folded, 40 * 20, "les quarante lignes d'année sont rendues")

        for year in Self.years { model.periodTree.toggleYear(year) }
        XCTAssertEqual(model.periodTree.expandedYears.count, 40)
        assertLayoutIsStable(await settle(), against: reference, "quarante années dépliées")
        XCTAssertGreaterThan(sidebarScrollHeight(), folded + 40 * 3 * 20, "les 120 lignes de mois et de « Sans mois » sont rendues : la barre latérale défile")

        model.periodTree.toggleCollapsed()
        let hidden = await settle()
        assertLayoutIsStable(hidden, against: reference, "arbre replié par le chevron de la bibliothèque")
        XCTAssertLessThan(sidebarScrollHeight(), folded, "l'arbre replié ne laisse que les autres sections")
        model.periodTree.toggleCollapsed()
        assertLayoutIsStable(await settle(), against: reference, "arbre de nouveau déplié")
    }

    func testChoosingAPeriodDoesNotMoveTheSidebarScrollPosition() async throws {
        try addFortyYears()
        await mount()
        for year in Self.years { model.periodTree.toggleYear(year) }
        let reference = await settle()
        let scroll = try XCTUnwrap(sidebarScrollView())
        XCTAssertGreaterThan(sidebarScrollHeight(), scroll.contentView.bounds.height + 300, "assez de lignes pour défiler")
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 300))
        scroll.reflectScrolledClipView(scroll.contentView)
        await settle()
        let before = scroll.contentView.bounds.origin.y
        XCTAssertEqual(before, 300, accuracy: 1)

        model.selectPeriod(.month(year: 2010, month: 12))
        let chosen = await settle()
        XCTAssertEqual(scroll.contentView.bounds.origin.y, before, accuracy: 1, "choisir une période ne fait pas sauter la barre latérale")
        assertLayoutIsStable(chosen, against: reference, "une période choisie dans l'arbre", checksGrid: false)
        model.periodTree.toggleYear(1995)
        await settle()
        XCTAssertEqual(scroll.contentView.bounds.origin.y, before, accuracy: 1, "plier une année au-dessus ne fait pas sauter non plus")
        model.leavePeriod()
        assertLayoutIsStable(await settle(), against: reference, "période quittée", checksGrid: false)
    }

    func testTheRowsFitAtTheNarrowestSidebarWidth() async throws {
        for path in ["2024/09/a.jpg", "2024/a.jpg", "b.jpg", "2024/12/c.jpg", "2024/10/d.jpg"] {
            try library.addImage(path, format: .jpeg, width: 16, height: 12)
        }
        expectedPhotos = 5
        await mount()
        let reference = try XCTUnwrap(measure())
        model.periodTree.toggleYear(2024)
        assertLayoutIsStable(await settle(), against: reference, "année dépliée : septembre, sans mois et hors structure")
        // La colonne se réduit au plus étroit permis (200 pt) : la ligne la plus indentée doit encore tenir.
        let narrowest: CGFloat = 200
        XCTAssertGreaterThanOrEqual(reference.sidebar.width, narrowest)
        let font = NSFont.systemFont(ofSize: 13)
        let digits = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        func width(_ text: String, _ font: NSFont) -> CGFloat { ceil((text as NSString).size(withAttributes: [.font: font]).width) }
        // Un nombre à quatre chiffres, encore provisoire (« 8 888… ») : le cas le plus large d'un mois ou d'une année.
        let countWidth = width(PeriodText.count(8_888, provisional: true), digits)
        let outerPadding: CGFloat = 20, rowPadding: CGFloat = 20, gap: CGFloat = 8 + 4
        for (title, indent) in [
            (PeriodText.monthName(9), PeriodMetrics.monthIndent), ("Septembre", PeriodMetrics.monthIndent),
            (PeriodText.withoutMonthTitle, PeriodMetrics.monthIndent), (PeriodText.outsideTitle, PeriodMetrics.chevronInset),
            (PeriodText.yearText(2024), PeriodMetrics.yearIndent),
        ] {
            let needed = outerPadding + indent + rowPadding + width(title, font) + gap + countWidth
            XCTAssertLessThanOrEqual(needed, narrowest, "« \(title) » et son nombre tiennent à la largeur minimale de la barre latérale")
        }
    }

    func testAnAbsentLibraryKeepsTheTreeAndTheLayout() async throws {
        try PeriodLibraryFixtures.populate(library)
        await mount()
        let reference = try XCTUnwrap(measure())
        model.shutDown()
        window.orderOut(nil)
        let treeBefore = model.periodTree.index.years.map(\.year)

        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: AbsentFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
        await model.start()?.value
        await waitUntil { self.model.selectedLibrary?.state == .missing && self.model.photos.count == PeriodLibraryFixtures.photoCount }
        mountWindow()
        let missing = await settle()
        XCTAssertEqual(model.selectedLibrary?.state, .missing)
        XCTAssertEqual(model.periodTree.index.years.map(\.year), treeBefore)
        XCTAssertTrue(model.hasPeriodTree)
        XCTAssertEqual(missing.fitting, reference.fitting, "bibliothèque absente avec son arbre : taille minimale inchangée")
        XCTAssertEqual(missing.sidebar, reference.sidebar, "barre latérale inchangée")
        XCTAssertLessThanOrEqual(missing.fitting.height, 640)
        XCTAssertLessThanOrEqual(missing.fitting.width, 1020)
        model.selectPeriod(.year(2023))
        let chosen = await settle()
        XCTAssertEqual(chosen.fitting, reference.fitting)
        XCTAssertEqual(chosen.sidebar, reference.sidebar)
    }

    // MARK: - Barre et message d'une période

    func testThePeriodBarAndTheEmptyPeriodMessageKeepTheLayoutAtTheNarrowestWindow() async throws {
        try PeriodLibraryFixtures.populate(library)
        await mount()
        let reference = await settle()
        XCTAssertEqual(reference.fitting.height, 640)
        XCTAssertGreaterThan(reference.grid.height, 100)

        for selection in [PeriodSelection.month(year: 2024, month: 3), .year(2023), .yearWithoutMonth(2024), .outside] {
            model.selectPeriod(selection)
            assertLayoutIsStable(await settle(), against: reference, "barre de la période \(selection)")
        }
        // Période devenue vide : le message remplace la grille, la fenêtre ne change pas de taille.
        model.selectPeriod(.month(year: 2024, month: 11))
        try FileManager.default.removeItem(at: library.url("2024/11/n1.jpg"))
        model.refresh()
        await waitUntil { self.model.libraryRun.activeRun == nil && self.model.displayedPhotos.isEmpty }
        let empty = await settle()
        XCTAssertNotNil(model.viewScope.activePeriod)
        assertLayoutIsStable(empty, against: reference, "période vide", checksGrid: false)
        model.leavePeriod()
        await waitUntil { self.model.displayedPhotoCount == PeriodLibraryFixtures.photoCount - 1 }
        assertLayoutIsStable(await settle(), against: reference, "période quittée", checksGrid: false)
    }

    func testThreeColumnsAndMinimumSizeAreUnchangedWithAndWithoutATree() async throws {
        try library.addImage("a.jpg", format: .jpeg, width: 16, height: 12)
        try library.addImage("b/c.jpg", format: .jpeg, width: 16, height: 12)
        expectedPhotos = 2
        await mount()
        let flat = await settle()
        XCTAssertFalse(model.hasPeriodTree)

        model.shutDown()
        window.orderOut(nil)
        library.remove()
        library = try TemporaryLibrary(prefix: "culling-period-layout-tree")
        try PeriodLibraryFixtures.populate(library)
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-period-layout-\(UUID().uuidString)")
        expectedPhotos = PeriodLibraryFixtures.photoCount
        await mount()
        let withTree = await settle()
        XCTAssertTrue(model.hasPeriodTree)
        XCTAssertEqual(withTree.fitting, flat.fitting, "la taille minimale de la fenêtre ne dépend pas de l'arbre")
        XCTAssertEqual(withTree.sidebar.width, flat.sidebar.width, accuracy: 0.5, "la largeur de la barre latérale non plus")
        XCTAssertEqual(withTree.grid.width, flat.grid.width, accuracy: 0.5, "ni la colonne centrale")
        XCTAssertEqual(withTree.fitting, CGSize(width: 1020, height: 640))
    }
}

/// Dossier introuvable : la bibliothèque est « absente », ses photos restent listées d'après le catalogue.
private struct AbsentFolderAccess: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant { try OpenFolderAccess().makeGrant(for: url) }
    func open(_ library: Bibliotheque) -> FolderAccessOutcome { .unavailable(.missing) }
}
