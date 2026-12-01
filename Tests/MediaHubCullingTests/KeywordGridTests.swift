import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Grille filtrée par mot-clé (slice 003, story 2) : ce que la grille réelle
/// montre, ce que les flèches parcourent, ce que les touches de décision font, et
/// ce que devient le clavier pendant la saisie dans la recherche. Même montage
/// que `DecisionGridTests` : la fenêtre hors écran joue le rôle de SwiftUI et
/// redonne à la grille les photos AFFICHÉES du modèle ; les touches sont livrées
/// au premier répondeur, rien n'est envoyé au système.
@MainActor
final class KeywordGridTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var model: AppModel!
    private var subscription: AnyCancellable?

    private let lieuxArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Lieux", "Architecture"]), components: ["Lieux", "Architecture"]
    )

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-keyword-grid-\(UUID().uuidString)")
        preferencesName = "culling-test-keyword-grid-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-keyword-grid")
        try KeywordFixtures.populate(library)

        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
        await model.start()?.value

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.onSelectionChange = { [unowned self] in model.selectedPhotoID = $0 }
        grid.onDecision = { [unowned self] in model.decide($0) }
        grid.collectionView.windowIsMainAndActive = { _ in true }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        subscription = model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.render() }
        }

        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == KeywordFixtures.photoCount }
        model.openKeywordList()
        await waitUntil {
            model.libraryKeywords.first { $0.pathKey == self.lieuxArchitecture.pathKey }?.photoCount == 8
                && model.keywordIndexing == .idle && model.discovery == .idle
        }
        model.closeKeywordList()
        render()
        grid.layoutSubtreeIfNeeded()
        await waitUntil { !self.grid.collectionView.indexPathsForVisibleItems().isEmpty }
    }

    override func tearDown() async throws {
        subscription = nil
        model.shutDown()
        window.orderOut(nil)
        window = nil
        grid = nil
        model = nil
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Aides

    private func render() {
        guard let model, let libraryID = model.selectedLibraryID else { return }
        grid.apply(
            photos: model.displayedPhotos, libraryID: libraryID, rootURL: model.selectedRoot,
            thumbnails: model.thumbnails, selectedID: model.selectedPhotoID,
            focusToken: model.gridFocusToken, decisions: model.decisions
        )
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func settle() async { try? await Task.sleep(nanoseconds: 80_000_000) }

    private func key(_ characters: String, code: UInt16) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
        )!
        window.firstResponder?.keyDown(with: event)
    }

    private static let letterCodes: [String: UInt16] = ["p": 35, "r": 15, "x": 7, "u": 32]
    private func type(_ letter: String) { key(letter, code: Self.letterCodes[letter] ?? 0) }
    private func pressRight() { key("", code: 124) }
    private func pressLeft() { key("", code: 123) }

    private func filter() async {
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        await waitUntil { self.grid.photos.count == 8 }
        await settle()
        // Le clavier est rendu à la grille par le modèle ; une grille qui vient
        // de recevoir ses photos le reprend au tour de boucle suivant.
        _ = grid.focusGrid()
    }

    // MARK: - Ce que la grille montre

    func testTheGridShowsExactlyTheDisplayedPhotosAndTheCountersAgree() async {
        XCTAssertEqual(grid.photos.count, KeywordFixtures.photoCount)
        await filter()
        XCTAssertEqual(grid.photos.map(\.id), model.displayedPhotos.map(\.id))
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), model.displayedPhotoCount)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertEqual(model.libraryPhotoCount, KeywordFixtures.photoCount)

        model.clearKeywordFilter()
        await waitUntil { self.grid.photos.count == KeywordFixtures.photoCount }
        XCTAssertEqual(grid.photos.map(\.id), model.photos.map(\.id), "retirer le filtre rend la bibliothèque entière, dans son ordre")
    }

    // MARK: - Flèches : jamais hors de la grille filtrée

    func testArrowsStayInsideTheFilteredGridAndNeverLandOnAHiddenPhoto() async {
        await filter()
        let allowed = Set(model.displayedPhotos.map(\.id))
        for _ in 0..<12 {
            pressRight()
            if let id = model.selectedPhotoID { XCTAssertTrue(allowed.contains(id), "photo masquée sélectionnée") }
        }
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos.last?.id, "bloquée sur la dernière photo affichée")
        let last = model.selectedPhotoID
        pressRight()
        XCTAssertEqual(model.selectedPhotoID, last)
        for _ in 0..<12 { pressLeft() }
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos.first?.id)
        XCTAssertEqual(grid.selectedID, model.selectedPhotoID, "grille et modèle montrent la même sélection")
        XCTAssertEqual(model.selectedPhoto?.id, model.selectedPhotoID, "l'aperçu suit la sélection")
    }

    func testAFilterThatHidesTheSelectionClearsItInTheGridToo() async {
        // Sélection d'une photo qui ne porte pas le mot-clé.
        let hidden = model.photos.first { $0.relativePath == "sans-mot-cle.jpg" }!
        grid.collectionView.selectionIndexPaths = [IndexPath(item: model.photos.firstIndex { $0.id == hidden.id }!, section: 0)]
        grid.collectionView(grid.collectionView, didSelectItemsAt: grid.collectionView.selectionIndexPaths)
        XCTAssertEqual(model.selectedPhotoID, hidden.id)

        await filter()
        XCTAssertNil(model.selectedPhotoID)
        XCTAssertNil(grid.selectedID, "la grille n'a plus de sélection")
        XCTAssertNil(model.selectedPhoto)
    }

    // MARK: - Décisions et avance, par le clavier, dans la grille filtrée

    func testKeysDecideOnTheSelectedPhotoOfTheFilteredGridOnly() async {
        await filter()
        pressRight()
        pressRight()
        let target = model.selectedPhotoID!
        type("p")
        await waitUntil { self.model.decisions[target] == .keep }
        XCTAssertEqual(model.decisions, [target: .keep])
        XCTAssertEqual(model.selectedPhotoID, target, "sans avance, la sélection reste")
        await settle()
        XCTAssertEqual(model.displayedPhotoCount, 8, "décider ne retire pas la photo de la grille filtrée")
    }

    func testAutomaticAdvanceFollowsTheFilteredGridAndStopsAtItsEnd() async {
        model.setAdvanceAfterDecision(true)
        await filter()
        let displayed = model.displayedPhotos.map(\.id)
        pressRight()
        XCTAssertEqual(model.selectedPhotoID, displayed[0])

        type("p")
        await waitUntil { self.model.selectedPhotoID == displayed[1] }
        XCTAssertEqual(model.selectedPhotoID, displayed[1], "la photo suivante AFFICHÉE")
        await waitUntil { self.model.decisions[displayed[0]] == .keep }
        XCTAssertEqual(model.decisions[displayed[0]], .keep)

        // Jusqu'à la dernière photo affichée.
        for position in 1..<(displayed.count - 1) {
            XCTAssertEqual(model.selectedPhotoID, displayed[position])
            type("x")
            await waitUntil { self.model.selectedPhotoID == displayed[position + 1] }
        }
        XCTAssertEqual(model.selectedPhotoID, displayed.last)
        type("r")
        await waitUntil { self.model.decisions[displayed.last!] == .maybe }
        XCTAssertEqual(model.selectedPhotoID, displayed.last, "fin de la grille filtrée : la sélection reste")
        XCTAssertEqual(model.decisions[displayed.last!], .maybe)
        let hiddenIDs = Set(model.photos.map(\.id)).subtracting(displayed)
        XCTAssertTrue(hiddenIDs.allSatisfy { model.decisions[$0] == nil }, "aucune photo masquée n'a reçu de décision")
    }

    // MARK: - Saisie dans la recherche : les touches sont du texte

    func testLettersTypedInTheSearchFieldAreTextNeverDecisionsAndTheKeyboardComesBackOnClose() async {
        await filter()
        pressRight()
        let selected = model.selectedPhotoID!

        model.openKeywordList()
        render()
        await settle()

        // Champ de saisie de substitution : le champ réel de la liste est un
        // `TextField` SwiftUI, qui devient premier répondeur au clic.
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 160, height: 22))
        grid.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        XCTAssertFalse(grid.hasFocus)
        // Retour dans la fenêtre pendant la saisie : la grille ne reprend pas le focus.
        model.requestGridFocus()
        render()
        await settle()
        XCTAssertFalse(grid.hasFocus, "le champ garde le focus tant que la liste est ouverte")

        for letter in ["p", "r", "x", "u"] { type(letter) }
        await settle()
        XCTAssertEqual(model.decisions, [:], "aucune décision pendant la saisie")
        XCTAssertEqual(field.currentEditor()?.string, "prxu", "la saisie est allée au champ")
        XCTAssertEqual(model.selectedPhotoID, selected)

        // Fermer la liste rend le clavier à la grille : les raccourcis agissent de nouveau.
        field.removeFromSuperview()
        model.closeKeywordList()
        render()
        await waitUntil { self.grid.hasFocus }
        XCTAssertTrue(grid.hasFocus)
        type("p")
        await waitUntil { self.model.decisions[selected] == .keep }
        XCTAssertEqual(model.decisions, [selected: .keep])
    }

    func testChoosingAKeywordFromTheListHandsTheKeyboardBackToTheGrid() async {
        model.openKeywordList()
        render()
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 160, height: 22))
        grid.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))

        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        field.removeFromSuperview()
        render()
        await waitUntil { self.grid.hasFocus }
        XCTAssertTrue(grid.hasFocus, "choisir un mot-clé ferme la liste et rend le clavier à la grille")
        XCTAssertFalse(model.isKeywordListOpen)
    }

    // MARK: - Bibliothèque

    func testAnEmptyFilterShowsAnEmptyGridWhileTheFilterStaysAndRemovingItBringsThePhotosBack() async {
        model.applyKeywordFilter(pathKey: KeywordNormalization.key(of: ["Disparu"]), components: ["Disparu"])
        await waitUntil { self.grid.photos.isEmpty }
        XCTAssertEqual(grid.photos.count, 0)
        XCTAssertNotNil(model.keywordFilter)
        XCTAssertEqual(model.libraryPhotoCount, KeywordFixtures.photoCount)
        model.clearKeywordFilter()
        await waitUntil { self.grid.photos.count == KeywordFixtures.photoCount }
        XCTAssertEqual(grid.photos.count, KeywordFixtures.photoCount)
    }

    // MARK: - Actualisation (story 3)

    private func selectInGrid(_ id: Int64) {
        let index = model.displayedPhotos.firstIndex { $0.id == id }!
        grid.collectionView.selectionIndexPaths = [IndexPath(item: index, section: 0)]
        grid.collectionView(grid.collectionView, didSelectItemsAt: grid.collectionView.selectionIndexPaths)
    }

    func testARefreshKeepsTheRealGridItsSelectionAndItsKeyboardWhileItsPhotosFollowTheFiles() async throws {
        await filter()
        let target = try XCTUnwrap(model.displayedPhotos.first { $0.relativePath == "gothique.tiff" })
        selectInGrid(target.id)
        XCTAssertEqual(model.selectedPhotoID, target.id)
        try KeywordFixtures.mutateForRefresh(library)

        model.refresh()
        await waitUntil { self.model.activeRun == nil && self.grid.photos.count == 7 }
        await settle()

        XCTAssertEqual(grid.photos.map(\.id), model.displayedPhotos.map(\.id), "la grille montre les photos affichées après actualisation")
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), 7)
        XCTAssertEqual(model.selectedPhotoID, target.id)
        XCTAssertEqual(grid.selectedID, target.id, "la grille garde la sélection")
        // Le clavier agit aussitôt sur la photo sélectionnée.
        _ = grid.focusGrid()
        type("p")
        await waitUntil { self.model.decisions[target.id] == .keep }
        XCTAssertEqual(model.decisions, [target.id: .keep])
        XCTAssertEqual(model.selectedPhotoID, target.id)
    }

    func testARefreshThatDropsTheSelectionClearsItInTheGridAndSelectsNothingElse() async throws {
        await filter()
        let target = try XCTUnwrap(model.displayedPhotos.first { $0.relativePath == "archi-champs-multiples.jpg" })
        selectInGrid(target.id)
        XCTAssertEqual(grid.selectedID, target.id)
        try KeywordFixtures.mutateForRefresh(library)

        model.refresh()
        await waitUntil { self.model.activeRun == nil && self.grid.photos.count == 7 }
        await settle()

        XCTAssertNil(model.selectedPhotoID)
        XCTAssertNil(grid.selectedID, "la grille n'a plus de sélection et n'en a pas pris une autre")
        XCTAssertNil(model.selectedPhoto, "l'aperçu est vide")
        // Les touches ne décident rien sans sélection.
        _ = grid.focusGrid()
        type("p")
        await settle()
        XCTAssertEqual(model.decisions, [:])
    }

    func testARefreshWithoutFilterKeepsTheScrollPositionOfTheGrid() async throws {
        let scrollView: NSScrollView = grid
        grid.layoutSubtreeIfNeeded()
        let document = try XCTUnwrap(scrollView.documentView)
        guard document.frame.height > scrollView.contentView.bounds.height + 150 else {
            return XCTFail("la grille de 29 photos doit pouvoir défiler dans cette fenêtre pour ce test")
        }
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 120))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        let before = scrollView.documentVisibleRect.origin.y
        XCTAssertEqual(before, 120, accuracy: 1)
        try KeywordFixtures.mutateForRefresh(library)

        model.refresh()
        await waitUntil { self.model.activeRun == nil }
        await settle()

        XCTAssertEqual(grid.photos.count, KeywordFixtures.photoCount, "grille pleine, jamais vidée")
        XCTAssertEqual(scrollView.documentVisibleRect.origin.y, before, accuracy: 1, "la grille n'est pas ramenée en haut par l'actualisation")
    }
}
