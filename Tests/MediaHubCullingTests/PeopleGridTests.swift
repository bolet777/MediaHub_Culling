import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Grille réelle de la vue d'une personne (slice 006) : ce qu'elle montre, ce que les flèches parcourent, ce
/// que les touches de décision font, l'avance automatique sur **la grille de la personne**, le clavier rendu à
/// la grille après un clic sur une ligne et après « Quitter la personne ». Même montage que
/// `ManualCollectionGridTests` : la fenêtre hors écran joue le rôle de SwiftUI ; les touches sont livrées au
/// premier répondeur, rien n'est envoyé au système.
@MainActor
final class PeopleGridTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var model: AppModel!
    private var subscription: AnyCancellable?
    private var fixtures: [PeopleFixture] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-people-grid-\(UUID().uuidString)")
        preferencesName = "culling-test-people-grid-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-people-grid")
        fixtures = try PeopleLibraryFixtures.populate(library)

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
        await waitUntil { self.model.photos.count == PeopleLibraryFixtures.photoCount && self.model.libraryRun.activeRun == nil }
        await waitUntil { self.model.libraryRun.keywordIndexing == .idle && self.model.libraryRun.discovery == .idle }
        await waitUntil { self.model.peopleList.people.count == PeopleLibraryFixtures.expectedPeople.count }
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

    /// Ouvre la vue de « Thomas » (8 photos non contiguës) sans toucher au focus : c'est le modèle qui le rend.
    private func openThomas() async throws {
        let thomas = try XCTUnwrap(model.peopleList.people.first { $0.displayName == "Thomas" })
        model.selectPerson(nameKey: thomas.nameKey, displayName: thomas.displayName)
        await waitUntil { self.grid.photos.count == thomas.photoCount }
        await waitUntil { self.grid.hasFocus }
    }

    // MARK: - Ce que la grille montre

    func testTheGridShowsExactlyThePersonsPhotosInLibraryOrderAndTheCountersAgree() async throws {
        XCTAssertEqual(grid.photos.count, PeopleLibraryFixtures.photoCount)
        try await openThomas()
        XCTAssertEqual(grid.photos.count, 8)
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), 8)
        XCTAssertEqual(grid.photos.map(\.id), model.displayedPhotos.map(\.id))
        XCTAssertEqual(model.peopleList.people.first { $0.displayName == "Thomas" }?.photoCount, 8, "ligne == grille")
        XCTAssertEqual(model.displayedPhotoCount, 8, "barre == grille")
        let expected = Set(["P02", "P03", "P05", "P08", "P14", "P15", "P18", "P27"].map { id in fixtures.first { $0.id == id }!.path })
        XCTAssertEqual(Set(grid.photos.map(\.relativePath)), expected)

        model.leavePerson()
        await waitUntil { self.grid.photos.count == PeopleLibraryFixtures.photoCount }
        XCTAssertEqual(grid.photos.map(\.id), model.photos.map(\.id), "quitter rend la bibliothèque entière")
    }

    // MARK: - Clavier

    func testTheKeyboardIsBackOnTheGridAfterAClickOnARowAndAfterLeavingThePerson() async throws {
        try await openThomas()
        XCTAssertTrue(grid.hasFocus, "le clavier est à la grille après le clic sur une ligne")
        pressRight()
        let first = model.selectedPhotoID
        XCTAssertEqual(first, model.displayedPhotos.first?.id, "les flèches agissent aussitôt")
        type("p")
        await waitUntil { first.map { self.model.decisionState.decisions[$0] == .keep } ?? false }
        XCTAssertEqual(model.decisionState.decisions.count, 1)

        model.leavePerson()
        await waitUntil { self.grid.photos.count == PeopleLibraryFixtures.photoCount && self.grid.hasFocus }
        XCTAssertTrue(grid.hasFocus, "le clavier est à la grille après « Quitter la personne »")
        pressRight()
        XCTAssertNotNil(model.selectedPhotoID)
        type("x")
        await waitUntil { self.model.decisionState.decisions.count == 2 }
        XCTAssertEqual(model.decisionState.decisions.count, 2)
    }

    func testArrowsStayInsideThePersonAndNeverLandOnAPhotoOutsideIt() async throws {
        try await openThomas()
        await settle()
        let allowed = Set(model.displayedPhotos.map(\.id))
        for _ in 0..<12 {
            pressRight()
            if let id = model.selectedPhotoID { XCTAssertTrue(allowed.contains(id), "photo hors personne sélectionnée") }
        }
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos.last?.id)
        for _ in 0..<12 { pressLeft() }
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos.first?.id)
        XCTAssertEqual(grid.selectedID, model.selectedPhotoID)
        XCTAssertEqual(model.selectedPhoto?.id, model.selectedPhotoID, "l'aperçu suit la sélection")
    }

    // MARK: - Décisions et avance

    func testDecisionKeysActOnTheSelectedPhotoOnlyAndDoNotRemoveItFromThePerson() async throws {
        try await openThomas()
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
        XCTAssertEqual(model.displayedPhotoCount, 8, "décider ne retire pas la photo de la vue")
        XCTAssertEqual(model.peopleList.people.first { $0.displayName == "Thomas" }?.photoCount, 8, "la décision reste attachée à la photo, pas à la personne")
    }

    func testAutomaticAdvanceFollowsThePersonsGridAndStopsAtItsEnd() async throws {
        model.setAdvanceAfterDecision(true)
        try await openThomas()
        let members = model.displayedPhotos.map(\.id)
        // Point de départ : une photo de la personne dont la suivante de la bibliothèque n'est pas la suivante de la personne.
        let start = try XCTUnwrap(members.indices.dropLast().first { index in
            let libraryIndex = model.photos.firstIndex { $0.id == members[index] }!
            return model.photos[libraryIndex + 1].id != members[index + 1]
        })
        model.selectedPhotoID = members[start]
        await waitUntil { self.grid.selectedID == members[start] }
        type("p")
        await waitUntil { self.model.selectedPhotoID == members[start + 1] }
        XCTAssertEqual(model.selectedPhotoID, members[start + 1], "la photo suivante de la personne, pas celle de la bibliothèque")
        for position in (start + 1)..<(members.count - 1) {
            type("x")
            await waitUntil { self.model.selectedPhotoID == members[position + 1] }
        }
        XCTAssertEqual(model.selectedPhotoID, members.last)
        type("r")
        await waitUntil { self.model.decisionState.decisions[members.last!] == .maybe }
        XCTAssertEqual(model.selectedPhotoID, members.last, "fin de la vue : la sélection reste")
        let outside = Set(model.photos.map(\.id)).subtracting(members)
        XCTAssertTrue(outside.allSatisfy { model.decisionState.decisions[$0] == nil }, "aucune photo hors de la personne n'a reçu de décision")
    }

    // MARK: - Photo qui sort sans geste

    func testAPhotoThatVanishesWhileSelectedClearsTheSelectionAndLeavesThePerson() async throws {
        try await openThomas()
        pressRight()
        pressRight()
        let selected = try XCTUnwrap(model.selectedPhoto)
        try FileManager.default.removeItem(at: library.url(selected.relativePath))
        model.refresh()
        await waitUntil { self.model.libraryRun.activeRun == nil && self.grid.photos.count == 7 }
        XCTAssertEqual(grid.photos.count, 7, "la photo disparue quitte la vue")
        XCTAssertNil(model.selectedPhotoID, "sélection vidée, sans en choisir une autre")
        XCTAssertNil(grid.selectedID)
        XCTAssertEqual(model.viewScope.activePerson?.displayName, "Thomas", "la vue reste ouverte")
        XCTAssertEqual(model.displayedPhotoCount, model.peopleList.people.first { $0.displayName == "Thomas" }?.photoCount)
    }
}
