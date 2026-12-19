import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Régression de l'essai manuel de la story 2 : en ouvrant « Mots-clés », la
/// disposition de la fenêtre changeait (barre latérale vide, haut de la grille
/// coupé, grille qui ne défile plus).
///
/// **Cause** : les textes multilignes de la liste (et de la barre) étaient
/// posés avec `.fixedSize(horizontal: false, vertical: true)` dans un conteneur
/// de largeur flexible. SwiftUI mesure alors leur hauteur à une largeur
/// minuscule, le texte se casse presque lettre par lettre, et la taille
/// minimale de toute la fenêtre passait de 640 à plus de 2 200 points : le
/// `NSSplitView` (barre latérale comprise) devenait plus haut que la fenêtre
/// et était décalé vers le haut.
///
/// Ces tests montent la **vraie** `LibraryWindow` dans une fenêtre hors écran et
/// comparent la géométrie avant, pendant et après. Ils prouvent la géométrie
/// de la hiérarchie de vues, **pas le rendu graphique** : l'essai dans la vraie
/// fenêtre reste à faire à la main (`quickstart.md`).
@MainActor
final class KeywordLayoutTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow!
    private var host: NSHostingView<AnyView>!

    private let lieuxArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Lieux", "Architecture"]), components: ["Lieux", "Architecture"]
    )
    private let architecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Architecture"]), components: ["Architecture"]
    )

    private var catalogFile: URL { support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName) }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-keyword-layout-\(UUID().uuidString)")
        preferencesName = "culling-test-layout-preferences-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-keyword-layout")
        try KeywordFixtures.populate(library)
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

    // MARK: - Indexeur commandé par le test (story 3)

    private actor Latch {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func open() {
            isOpen = true
            waiters.forEach { $0.resume() }
            waiters = []
        }
    }

    private enum IndexerMode: Sendable {
        case real
        case outcome(KeywordIndexOutcome)
        /// En cours jusqu'à l'ouverture du loquet, puis vraie lecture.
        case gated(Latch)
    }

    private final class IndexerControl: @unchecked Sendable {
        private let lock = NSLock()
        private var current = IndexerMode.real
        var mode: IndexerMode {
            get { lock.lock(); defer { lock.unlock() }; return current }
            set { lock.lock(); defer { lock.unlock() }; current = newValue }
        }
    }

    private struct ControlledIndexer: KeywordIndexing {
        let catalog: Catalog
        let control: IndexerControl
        func run(
            library: Bibliotheque, root: URL, retryUnreadable: Bool,
            progress: @Sendable (Int, Int) -> Void
        ) async -> KeywordIndexOutcome {
            switch control.mode {
            case let .outcome(outcome):
                return outcome
            case let .gated(latch):
                progress(7, 29)
                await latch.wait()
            case .real:
                break
            }
            return await KeywordIndexer(catalog: catalog).run(
                library: library, root: root, retryUnreadable: retryUnreadable, progress: progress
            )
        }
    }

    // MARK: - Montage

    /// `idle` : indexeur inerte (aucun mot-clé lu), pour les tests qui abîment le catalogue.
    private func mount(idle: Bool = false, control: IndexerControl? = nil) async {
        var indexer: (@Sendable (Catalog) -> any KeywordIndexing)?
        if idle { indexer = { _ in IdleKeywordIndexer() } }
        if let control { indexer = { ControlledIndexer(catalog: $0, control: control) } }
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: indexer, chooseFolder: { nil }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == KeywordFixtures.photoCount }
        if !idle {
            model.openKeywordList()
            await waitUntil {
                self.model.keywordList.keywords.first { $0.pathKey == self.lieuxArchitecture.pathKey }?.photoCount == 8
                    && self.model.libraryRun.keywordIndexing == .idle && self.model.libraryRun.discovery == .idle
            }
            model.closeKeywordList()
        }
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        // Même racine que l'application : taille minimale 1020 × 640, thème sombre.
        host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        await settle()
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    // MARK: - Géométrie

    struct Geometry: Equatable {
        /// Plus petite taille que SwiftUI accepte pour la fenêtre.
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
        // Sans photo affichée (filtre sans résultat), la grille est remplacée par un message.
        let grid = find(PhotoGridView.self, in: host).first.map(frame) ?? .zero
        return Geometry(fitting: host.fittingSize, content: frame(host), split: frame(split), sidebar: frame(sidebar), grid: grid)
    }

    /// Attend que la géométrie se stabilise (deux mesures identiques de suite).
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

    /// Ce qui ne doit **jamais** changer quand la liste, le filtre ou une bannière apparaissent :
    /// la taille minimale, les trois colonnes, la place de la grille dans la fenêtre.
    private func assertLayoutIsStable(
        _ now: Geometry, against reference: Geometry, _ context: String, checksGrid: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(now.fitting, reference.fitting, "\(context) : la taille minimale de la fenêtre a changé", file: file, line: line)
        XCTAssertLessThanOrEqual(now.fitting.height, 640, "\(context) : la fenêtre exigerait plus de 640 pt de haut", file: file, line: line)
        XCTAssertEqual(now.content, reference.content, "\(context) : le contenu a bougé", file: file, line: line)
        XCTAssertEqual(now.split, now.content, "\(context) : le split view doit occuper exactement la fenêtre (pas décalé, pas plus haut)", file: file, line: line)
        XCTAssertEqual(now.sidebar, reference.sidebar, "\(context) : la barre latérale a changé de dimensions ou de place", file: file, line: line)
        guard checksGrid else { return }
        XCTAssertEqual(now.grid.minX, reference.grid.minX, accuracy: 0.5, "\(context) : colonne centrale déplacée", file: file, line: line)
        XCTAssertEqual(now.grid.width, reference.grid.width, accuracy: 0.5, "\(context) : colonne centrale élargie ou rétrécie", file: file, line: line)
        XCTAssertGreaterThanOrEqual(now.grid.minY, now.content.minY - 0.5, "\(context) : grille sortie de la fenêtre (bas)", file: file, line: line)
        XCTAssertLessThanOrEqual(now.grid.maxY, now.content.maxY + 0.5, "\(context) : grille sortie de la fenêtre (haut coupé)", file: file, line: line)
    }

    private func assertGridScrolls(_ context: String, file: StaticString = #filePath, line: UInt = #line) async {
        let grid = find(PhotoGridView.self, in: host).first!
        let content = grid.documentView!.frame.height
        let visible = grid.contentView.bounds.height
        XCTAssertGreaterThan(content, visible, "\(context) : la grille doit être plus haute que sa zone visible pour défiler", file: file, line: line)
        grid.contentView.scroll(to: NSPoint(x: 0, y: 300))
        grid.reflectScrolledClipView(grid.contentView)
        XCTAssertEqual(grid.documentVisibleRect.origin.y, 300, accuracy: 1, "\(context) : la grille ne défile pas", file: file, line: line)
        grid.contentView.scroll(to: .zero)
        grid.reflectScrolledClipView(grid.contentView)
    }

    // MARK: - La régression

    func testOpeningTheKeywordListNeverChangesTheMinimumSizeNorTheThreeColumns() async throws {
        await mount()
        let reference = try XCTUnwrap(measure())
        XCTAssertEqual(reference.fitting.height, 640, "point de départ : la taille minimale est celle du cadre de l'application")
        await assertGridScrolls("avant")

        // Slice 026 (règle changée) : la liste est une section du panneau, posé **sur** la grille. Elle ne prend plus
        // de place « au-dessus de la grille, aux dépens de la grille » : la grille garde exactement sa place.
        model.openFilterPanel()
        model.loadKeywordList()
        let open = await settle()
        assertLayoutIsStable(open, against: reference, "liste ouverte")
        XCTAssertEqual(open.grid, reference.grid, "le panneau est une surface au-dessus : la grille ne bouge pas")
        XCTAssertGreaterThan(open.grid.height, 150, "la grille garde une hauteur utilisable")
        await assertGridScrolls("liste ouverte")

        model.keywordList.setSearchText("arch")
        assertLayoutIsStable(await settle(), against: reference, "recherche « arch »")
        model.keywordList.setSearchText("zzz-aucun")
        assertLayoutIsStable(await settle(), against: reference, "recherche sans résultat")
        model.keywordList.setSearchText("")
        assertLayoutIsStable(await settle(), against: reference, "recherche effacée")

        model.abandonFilterDraft()
        XCTAssertFalse(model.keywordList.isOpen, "abandonner le panneau referme la liste")
        let closed = await settle()
        assertLayoutIsStable(closed, against: reference, "liste refermée")
        XCTAssertEqual(closed, reference, "fermée, la disposition est exactement celle d'avant")
        await assertGridScrolls("liste refermée")
    }

    func testChoosingAKeywordAndRemovingTheFilterKeepsTheLayoutAndTheGridScrolling() async throws {
        await mount()
        let reference = try XCTUnwrap(measure())

        model.openKeywordList()
        await settle()
        model.applyKeywordFilter(pathKey: architecture.pathKey, components: architecture.components)
        let filtered = await settle()
        XCTAssertFalse(model.keywordList.isOpen)
        // La bibliothèque porte la limite IPTC : la barre ajoute sa mention (texte multiligne).
        XCTAssertTrue(model.keywordReadLimits.isPotentiallyIncomplete)
        assertLayoutIsStable(filtered, against: reference, "filtre actif avec mention d'incomplétude")
        XCTAssertLessThan(filtered.grid.height, reference.grid.height, "la barre du filtre prend de la place")
        XCTAssertGreaterThan(filtered.grid.height, 300)

        model.openKeywordList()
        assertLayoutIsStable(await settle(), against: reference, "liste rouverte avec un filtre actif")
        model.closeKeywordList()
        model.clearKeywordFilter()
        let cleared = await settle()
        XCTAssertEqual(cleared, reference, "filtre retiré : disposition d'origine")
        await assertGridScrolls("filtre retiré")
    }

    func testAFilterWithoutResultAndALongPathKeepTheLayout() async throws {
        await mount()
        let reference = try XCTUnwrap(measure())
        let long = Array(repeating: "Un composant de chemin très long pour la barre", count: 6)
        model.applyKeywordFilter(pathKey: KeywordNormalization.key(of: long), components: long)
        assertLayoutIsStable(await settle(), against: reference, "filtre sans résultat, chemin très long", checksGrid: false)
        XCTAssertEqual(model.displayedPhotos, [])
        model.clearKeywordFilter()
        let after = await settle()
        XCTAssertEqual(after, reference)
    }

    func testNarrowestWindowAndTheTallestListStillKeepTheLayout() async throws {
        await mount()
        window.setContentSize(NSSize(width: 1020, height: 640))
        let reference = await settle()
        XCTAssertGreaterThan(reference.grid.height, 100)
        model.openKeywordList()
        let open = await settle()
        assertLayoutIsStable(open, against: reference, "fenêtre minimale, liste ouverte")
        model.closeKeywordList()
        let after = await settle()
        XCTAssertEqual(after, reference)
    }

    // MARK: - Bannières : même mécanisme, même garantie

    func testErrorBannersDoNotChangeTheMinimumSizeEither() async throws {
        await mount(idle: true)
        // La colonne n'existe qu'avec une sélection : la référence est prise après, pour que la bannière
        // soit le seul changement mesuré.
        model.selectedPhotoID = model.photos[0].id
        let reference = await settle()
        model.openKeywordList()
        let withList = await settle()
        assertLayoutIsStable(withList, against: withList, "référence liste ouverte")

        // Bannière de décision : écriture refusée par un déclencheur réversible.
        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block BEFORE INSERT ON cull_decision BEGIN SELECT RAISE(ABORT, 'écriture refusée'); END",
            at: catalogFile)
        model.selectedPhotoID = model.photos[0].id
        model.decide(.keep)
        XCTAssertNotNil(model.decisionState.decisionError)
        assertLayoutIsStable(await settle(), against: reference, "bannière d'erreur de décision (liste ouverte)")

        // Bannière de lecture des mots-clés : le filtre ne peut pas lire le catalogue.
        try TestCatalog.rawExecute("ALTER TABLE src_tag RENAME TO src_tag_off", at: catalogFile)
        model.applyKeywordFilter(pathKey: architecture.pathKey, components: architecture.components)
        XCTAssertNotNil(model.keywordError)
        assertLayoutIsStable(await settle(), against: reference, "bannière d'erreur de lecture des mots-clés")
        XCTAssertNil(model.viewScope.keywordFilter, "le filtre n'est pas appliqué à moitié")
    }

    // MARK: - Actualisation (story 3) : ligne d'état, bilan, avancement

    func testTheRefreshProgressRowAndItsReportKeepTheLayoutAndTheGridScrolling() async throws {
        let control = IndexerControl()
        await mount(control: control)
        let reference = try XCTUnwrap(measure())
        let latch = Latch()
        control.mode = .gated(latch)

        model.refresh()
        await waitUntil { self.model.libraryRun.activeRun == .refresh }
        let running = await settle()
        assertLayoutIsStable(running, against: reference, "actualisation en cours")
        XCTAssertEqual(model.libraryRun.activeRun, .refresh)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        await assertGridScrolls("actualisation en cours")

        await latch.open()
        await waitUntil { self.model.libraryRun.activeRun == nil }
        let done = await settle()
        XCTAssertNotNil(model.libraryRun.refreshReport, "le bilan est affiché")
        assertLayoutIsStable(done, against: reference, "bilan affiché")
        await assertGridScrolls("bilan affiché")

        model.dismissRefreshReport()
        let dismissed = await settle()
        XCTAssertNil(model.libraryRun.refreshReport)
        XCTAssertEqual(dismissed, reference, "bilan fermé : disposition d'origine")
    }

    func testTheStaleDataWarningAndTheReportKeepTheMinimumSizeEvenWithAFilterAndAtTheNarrowestWindow() async throws {
        let control = IndexerControl()
        await mount(control: control)
        window.setContentSize(NSSize(width: 1020, height: 640))
        let reference = await settle()
        model.applyKeywordFilter(pathKey: architecture.pathKey, components: architecture.components)
        let filtered = await settle()
        assertLayoutIsStable(filtered, against: reference, "filtre actif")

        control.mode = .outcome(.completed(read: 3, failedPhotos: 2, notReread: 4))
        model.refresh()
        await waitUntil { self.model.libraryRun.activeRun == nil }
        let stale = await settle()
        XCTAssertEqual(model.libraryRun.keywordFreshness, .stale(.filesNotReread(4)))
        XCTAssertEqual(model.libraryRun.refreshReport, KeywordRefreshReport(reread: 3, unreadablePhotos: 2, notReread: 4))
        XCTAssertNotNil(model.viewScope.keywordFilter, "le filtre reste actif")
        assertLayoutIsStable(stale, against: reference, "données en partie anciennes et bilan avec filtre actif")
        XCTAssertGreaterThan(stale.grid.height, 100, "la grille garde une hauteur utilisable")

        control.mode = .outcome(.catalogFailed(read: 0, message: "écriture refusée"))
        model.refresh()
        await waitUntil { self.model.libraryRun.activeRun == nil }
        assertLayoutIsStable(await settle(), against: reference, "lecture arrêtée par une erreur du catalogue")
        XCTAssertEqual(model.libraryRun.keywordFreshness, .stale(.readStopped(read: 0)))
    }
}
