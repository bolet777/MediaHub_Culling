import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Grille réelle de la vue d'une période (slice 007, T011) : ce qu'elle montre, ce que les flèches parcourent, ce
/// que les touches de décision font, l'avance automatique **dans la période**, le clavier rendu à la grille après
/// le choix d'une période et après « Toute la bibliothèque ». Même montage que `PeopleGridTests` : la fenêtre hors
/// écran joue le rôle de SwiftUI ; les touches sont livrées au premier répondeur, rien n'est envoyé au système.
@MainActor
final class PeriodGridTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var model: AppModel!
    private var subscription: AnyCancellable?

    /// Mars 2024 : huit photos, dont trois dans un sous-dossier profond (écrites à la main).
    private let march2024 = PeriodLibraryFixtures.libraryOrder(
        (1 ... 3).map { "2024/03/Export/Retouchees/r\($0).jpg" } + (1 ... 5).map { "2024/03/f\($0).jpg" }
    )
    private let march = PeriodSelection.month(year: 2024, month: 3)

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-period-grid-\(UUID().uuidString)")
        preferencesName = "culling-test-period-grid-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-period-grid")
        try PeriodLibraryFixtures.populate(library)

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
        await waitUntil { self.model.photos.count == PeriodLibraryFixtures.photoCount && self.model.libraryRun.activeRun == nil }
        await waitUntil { self.model.libraryRun.keywordIndexing == .idle && self.model.libraryRun.discovery == .idle }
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
            focusToken: model.gridFocusToken, decisions: model.decisionState.decisions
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

    /// Ouvre une période sans toucher au focus : c'est le modèle qui le rend.
    private func open(_ selection: PeriodSelection, count: Int) async {
        model.selectPeriod(selection)
        await waitUntil { self.grid.photos.count == count }
        await waitUntil { self.grid.hasFocus }
    }

    private func photoID(_ path: String) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    // MARK: - Ce que la grille montre

    func testTheGridShowsExactlyThePeriodsPhotosInLibraryOrderAndTheCountersAgree() async throws {
        XCTAssertEqual(grid.photos.count, PeriodLibraryFixtures.photoCount)
        await open(march, count: 8)
        XCTAssertEqual(grid.photos.map(\.relativePath), march2024, "exactement mars 2024, sous-dossiers profonds compris, dans l'ordre de la bibliothèque")
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), 8)
        XCTAssertEqual(grid.photos.map(\.id), model.displayedPhotos.map(\.id))
        XCTAssertEqual(model.periodTree.index.count(of: march), 8, "ligne == grille")
        XCTAssertEqual(model.displayedPhotoCount, 8, "barre == grille")

        model.leavePeriod()
        await waitUntil { self.grid.photos.count == PeriodLibraryFixtures.photoCount }
        XCTAssertEqual(grid.photos.map(\.id), model.photos.map(\.id), "quitter rend la bibliothèque entière")
    }

    // MARK: - Clavier

    func testTheKeyboardIsBackOnTheGridAfterAClickOnARowAndAfterLeavingThePeriod() async throws {
        await open(march, count: 8)
        XCTAssertTrue(grid.hasFocus, "le clavier est à la grille après le clic sur une ligne")
        pressRight()
        let first = model.selectedPhotoID
        XCTAssertEqual(first, model.displayedPhotos.first?.id, "les flèches agissent aussitôt")
        type("p")
        await waitUntil { first.map { self.model.decisionState.decisions[$0] == .keep } ?? false }
        XCTAssertEqual(model.decisionState.decisions.count, 1)

        model.leavePeriod()
        await waitUntil { self.grid.photos.count == PeriodLibraryFixtures.photoCount && self.grid.hasFocus }
        XCTAssertTrue(grid.hasFocus, "le clavier est à la grille après « Toute la bibliothèque »")
        pressRight()
        XCTAssertNotNil(model.selectedPhotoID)
        type("x")
        await waitUntil { self.model.decisionState.decisions.count == 2 }
        XCTAssertEqual(model.decisionState.decisions.count, 2)
    }

    func testFoldingTheTreeDoesNotTakeTheKeyboardAwayFromTheGrid() async throws {
        await open(march, count: 8)
        pressRight()
        model.periodTree.toggleYear(2024)
        model.periodTree.toggleCollapsed()
        await settle()
        XCTAssertTrue(grid.hasFocus, "un dépliage ne déplace pas le focus")
        pressRight()
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos[1].id, "les flèches agissent encore")
    }

    func testArrowsStayInsideThePeriodAndNeverLandOnAPhotoOutsideIt() async throws {
        await open(march, count: 8)
        await settle()
        let allowed = Set(model.displayedPhotos.map(\.id))
        for _ in 0 ..< 12 {
            pressRight()
            if let id = model.selectedPhotoID { XCTAssertTrue(allowed.contains(id), "photo hors période sélectionnée") }
        }
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos.last?.id)
        for _ in 0 ..< 12 { pressLeft() }
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos.first?.id)
        XCTAssertEqual(grid.selectedID, model.selectedPhotoID)
        XCTAssertEqual(model.selectedPhoto?.id, model.selectedPhotoID, "l'aperçu suit la sélection")
    }

    func testChangingPeriodClearsTheSelectionAndThePreviewWhenItsPhotoIsNotInTheNewOne() async throws {
        await open(march, count: 8)
        pressRight()
        XCTAssertNotNil(model.selectedPhoto, "un aperçu existe")
        await open(.month(year: 2023, month: 7), count: 6)
        XCTAssertNil(model.selectedPhotoID, "la photo de mars n'est pas dans juillet 2023")
        XCTAssertNil(model.selectedPhoto, "l'aperçu est vidé avec la sélection")
        XCTAssertNil(grid.selectedID)
    }

    // MARK: - Décisions et avance

    func testDecisionKeysActOnTheSelectedPhotoOnlyAndDoNotRemoveItFromThePeriod() async throws {
        await open(march, count: 8)
        pressRight()
        pressRight()
        let target = try XCTUnwrap(model.selectedPhotoID)
        type("p")
        await waitUntil { self.model.decisionState.decisions[target] == .keep }
        type("x")
        await waitUntil { self.model.decisionState.decisions[target] == .reject }
        type("u")
        await waitUntil { self.model.decisionState.decisions[target] == nil }
        type("r")
        await waitUntil { self.model.decisionState.decisions[target] == .maybe }
        XCTAssertEqual(model.decisionState.decisions, [target: .maybe])
        XCTAssertEqual(model.selectedPhotoID, target, "sans avance, la sélection reste")
        XCTAssertEqual(model.displayedPhotoCount, 8, "décider ne retire pas la photo de la période")
        XCTAssertEqual(model.periodTree.index.count(of: march), 8, "la décision reste attachée à la photo, pas à la période")
    }

    func testADecisionTakenInAPeriodIsTheDecisionOfThePhotoEverywhere() async throws {
        await open(march, count: 8)
        pressRight()
        let target = try XCTUnwrap(model.selectedPhotoID)
        type("p")
        await waitUntil { self.model.decisionState.decisions[target] == .keep }
        await open(.year(2024), count: 11)
        XCTAssertEqual(model.decisionState.decisions[target], .keep, "la même photo, dans l'année : même décision")
        model.leavePeriod()
        await waitUntil { self.grid.photos.count == PeriodLibraryFixtures.photoCount }
        XCTAssertEqual(model.decisionState.decisions[target], .keep, "après la sortie : toujours décidée")
        XCTAssertEqual(model.decisionState.decisions.count, 1)
    }

    func testAutomaticAdvanceFollowsThePeriodsGridAndStopsAtItsEnd() async throws {
        model.setAdvanceAfterDecision(true)
        // « Hors structure » : trois photos qui ne se suivent pas dans la bibliothèque.
        await open(.outside, count: 3)
        let members = model.displayedPhotos.map(\.id)
        XCTAssertEqual(model.displayedPhotos.map(\.relativePath), ["2024-05/autre-forme.jpg", "Archive/2021/05/ancien.jpg", "vrac.jpg"])
        let first = model.photos.firstIndex { $0.id == members[0] }!
        XCTAssertNotEqual(model.photos[first + 1].id, members[1], "la suivante de la bibliothèque n'est pas la suivante de la période")
        model.selectedPhotoID = members[0]
        await waitUntil { self.grid.selectedID == members[0] }
        type("p")
        await waitUntil { self.model.selectedPhotoID == members[1] }
        XCTAssertEqual(model.selectedPhotoID, members[1], "la photo suivante de la période, pas celle de la bibliothèque")
        type("x")
        await waitUntil { self.model.selectedPhotoID == members[2] }
        XCTAssertEqual(model.selectedPhotoID, members[2])
        type("r")
        await waitUntil { self.model.decisionState.decisions[members[2]] == .maybe }
        XCTAssertEqual(model.selectedPhotoID, members[2], "fin de la période : la sélection reste")
        let outside = Set(model.photos.map(\.id)).subtracting(members)
        XCTAssertTrue(outside.allSatisfy { model.decisionState.decisions[$0] == nil }, "aucune photo hors de la période n'a reçu de décision")
    }
}
