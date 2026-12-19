import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Grille réelle d'une collection manuelle (slice 005) : ce qu'elle montre, ce que les flèches
/// parcourent, ce que les touches de décision font, l'avance automatique sur **la grille de la
/// collection**, la voisine après un retrait, le clavier rendu à la grille. Même montage que
/// `KeywordGridTests` : la fenêtre hors écran joue le rôle de SwiftUI et redonne à la grille les photos
/// AFFICHÉES du modèle ; les touches sont livrées au premier répondeur, rien n'est envoyé au système.
@MainActor
final class ManualCollectionGridTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var model: AppModel!
    private var subscription: AnyCancellable?
    private var collectionID: Int64!
    private var memberPaths: [String] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-manual-grid-\(UUID().uuidString)")
        preferencesName = "culling-test-manual-grid-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-manual-grid")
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
        await waitUntil { self.model.photos.count == KeywordFixtures.photoCount && self.model.libraryRun.activeRun == nil }
        await waitUntil { self.model.libraryRun.keywordIndexing == .idle && self.model.libraryRun.discovery == .idle }
        render()
        grid.layoutSubtreeIfNeeded()
        await waitUntil { !self.grid.collectionView.indexPathsForVisibleItems().isEmpty }

        // Une collection de cinq photos non contiguës de la bibliothèque.
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("À imprimer")
        model.submitCollectionDraft()
        collectionID = try XCTUnwrap(model.collectionLists.manualCollections.first).id
        let all = model.photos
        for index in [1, 4, 5, 12, 20] {
            model.selectedPhotoID = all[index].id
            model.addSelectedPhoto(toCollection: collectionID)
            memberPaths.append(all[index].relativePath)
        }
        model.selectedPhotoID = nil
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

    private func openCollection() async {
        model.selectManualCollection(id: collectionID)
        await waitUntil { self.grid.photos.count == self.memberPaths.count }
        await settle()
        _ = grid.focusGrid()
    }

    private func id(_ path: String) -> Int64 { model.photos.first { $0.relativePath == path }!.id }

    // MARK: - Ce que la grille montre

    func testTheGridShowsExactlyTheMembersInLibraryOrderAndTheThreeCountersAgree() async {
        XCTAssertEqual(grid.photos.count, KeywordFixtures.photoCount)
        await openCollection()
        XCTAssertEqual(grid.photos.map(\.relativePath), memberPaths, "les membres, dans l'ordre de la bibliothèque")
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), memberPaths.count)
        // SC-005 : ligne de la barre latérale == barre == grille.
        XCTAssertEqual(model.collectionLists.manualCollections.first?.presentCount, memberPaths.count)
        XCTAssertEqual(model.displayedPhotoCount, memberPaths.count)
        XCTAssertEqual(ManualCollectionText.count(model.collectionLists.manualCollections[0]), "5")
        XCTAssertEqual(ManualCollectionText.bar(name: "À imprimer", shown: model.displayedPhotoCount, total: model.libraryPhotoCount),
                       "Collection : À imprimer · 5 photos sur 29")

        model.leaveCollection()
        await waitUntil { self.grid.photos.count == KeywordFixtures.photoCount }
        XCTAssertEqual(grid.photos.map(\.id), model.photos.map(\.id), "quitter rend la bibliothèque entière, sans filtre à retirer")
    }

    func testAnEmptyCollectionShowsAnEmptyGrid() async throws {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Vide")
        model.submitCollectionDraft()
        let empty = try XCTUnwrap(model.collectionLists.manualCollections.first { $0.collection.name == "Vide" }).id
        model.selectManualCollection(id: empty)
        await waitUntil { self.grid.photos.isEmpty }
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), 0)
        XCTAssertEqual(model.collectionLists.manualCollections.first { $0.id == empty }?.presentCount, 0)
    }

    // MARK: - Flèches : jamais hors de la collection

    func testArrowsStayInsideTheCollectionAndNeverLandOnAPhotoOutsideIt() async {
        await openCollection()
        let allowed = Set(model.displayedPhotos.map(\.id))
        for _ in 0..<12 {
            pressRight()
            if let id = model.selectedPhotoID { XCTAssertTrue(allowed.contains(id), "photo hors collection sélectionnée") }
        }
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos.last?.id, "bloquée sur la dernière photo de la collection")
        for _ in 0..<12 { pressLeft() }
        XCTAssertEqual(model.selectedPhotoID, model.displayedPhotos.first?.id)
        XCTAssertEqual(grid.selectedID, model.selectedPhotoID, "grille et modèle montrent la même sélection")
        XCTAssertEqual(model.selectedPhoto?.id, model.selectedPhotoID, "l'aperçu suit la sélection")
    }

    // MARK: - Décisions et avance

    func testDecisionKeysActOnTheSelectedMemberOnlyAndDoNotChangeMemberships() async {
        await openCollection()
        pressRight()
        pressRight()
        let target = model.selectedPhotoID!
        type("p")
        await waitUntil { self.model.decisionState.decisions[target] == .keep }
        XCTAssertEqual(model.decisionState.decisions, [target: .keep])
        type("x")
        await waitUntil { self.model.decisionState.decisions[target] == .reject }
        type("u")
        await waitUntil { self.model.decisionState.decisions[target] == nil }
        type("r")
        await waitUntil { self.model.decisionState.decisions[target] == .maybe }
        XCTAssertEqual(model.decisionState.decisions, [target: .maybe])
        XCTAssertEqual(model.selectedPhotoID, target, "sans avance, la sélection reste")
        XCTAssertEqual(model.displayedPhotoCount, memberPaths.count, "décider ne retire pas la photo de la collection")
        XCTAssertEqual(model.collectionLists.manualCollections.first?.presentCount, memberPaths.count)
    }

    func testAutomaticAdvanceFollowsTheCollectionGridAndStopsAtItsEnd() async {
        model.setAdvanceAfterDecision(true)
        await openCollection()
        let members = model.displayedPhotos.map(\.id)
        pressRight()
        XCTAssertEqual(model.selectedPhotoID, members[0])
        let libraryNext = model.photos[model.photos.firstIndex { $0.id == members[0] }! + 1].id
        XCTAssertNotEqual(libraryNext, members[1], "point de départ : la suivante de la bibliothèque n'est pas celle de la collection")

        type("p")
        await waitUntil { self.model.selectedPhotoID == members[1] }
        XCTAssertEqual(model.selectedPhotoID, members[1], "la photo suivante de la collection")
        for position in 1..<(members.count - 1) {
            type("x")
            await waitUntil { self.model.selectedPhotoID == members[position + 1] }
        }
        XCTAssertEqual(model.selectedPhotoID, members.last)
        type("r")
        await waitUntil { self.model.decisionState.decisions[members.last!] == .maybe }
        XCTAssertEqual(model.selectedPhotoID, members.last, "fin de la collection : la sélection reste")
        let outside = Set(model.photos.map(\.id)).subtracting(members)
        XCTAssertTrue(outside.allSatisfy { model.decisionState.decisions[$0] == nil }, "aucune photo hors collection n'a reçu de décision")
    }

    // MARK: - Retrait de la photo courante, clavier rendu à la grille

    func testRemovingTheCurrentPhotoSelectsTheNeighborAndTheKeysWorkAtOnceWithoutAnyDecision() async {
        model.setAdvanceAfterDecision(true)
        await openCollection()
        let members = model.displayedPhotos.map(\.id)
        pressRight()
        pressRight()
        XCTAssertEqual(model.selectedPhotoID, members[1])

        model.removeSelectedPhotoFromActiveCollection()
        await waitUntil { self.grid.photos.count == members.count - 1 }
        XCTAssertEqual(grid.photos.map(\.id), [members[0], members[2], members[3], members[4]])
        XCTAssertEqual(model.selectedPhotoID, members[2], "la suivante de la grille")
        XCTAssertEqual(grid.selectedID, members[2], "la grille montre la même sélection")
        XCTAssertEqual(model.selectedPhoto?.id, members[2], "l'aperçu suit")
        XCTAssertTrue(model.decisionState.decisions.isEmpty, "aucune décision n'est écrite")

        // Le clavier est à la grille : les flèches et les lettres agissent aussitôt.
        await waitUntil { self.grid.hasFocus }
        XCTAssertTrue(grid.hasFocus, "le clavier est rendu à la grille")
        pressRight()
        XCTAssertEqual(model.selectedPhotoID, members[3])
        type("p")
        await waitUntil { self.model.decisionState.decisions[members[3]] == .keep }
        XCTAssertEqual(model.decisionState.decisions, [members[3]: .keep])
        XCTAssertEqual(model.selectedPhotoID, members[4], "l'avance automatique agit sur une VRAIE décision, pas sur le retrait")
    }

    func testRemovingTheLastThenTheOnlyPhotoLeavesTheNeighborThenNothing() async {
        await openCollection()
        let members = model.displayedPhotos.map(\.id)
        for _ in 0..<members.count { pressRight() }
        XCTAssertEqual(model.selectedPhotoID, members.last)
        model.removeSelectedPhotoFromActiveCollection()
        await waitUntil { self.grid.photos.count == members.count - 1 }
        XCTAssertEqual(model.selectedPhotoID, members[members.count - 2], "à défaut de suivante, la précédente")

        for _ in 0..<(members.count - 1) { model.removeSelectedPhotoFromActiveCollection() }
        await waitUntil { self.grid.photos.isEmpty }
        XCTAssertNil(model.selectedPhotoID)
        XCTAssertNil(grid.selectedID)
        XCTAssertNil(model.selectedPhoto, "aucune voisine : aucune photo, l'aperçu est vide")
        XCTAssertEqual(model.collectionLists.manualCollections.first?.presentCount, 0, "la collection reste, à 0")
        XCTAssertTrue(model.decisionState.decisions.isEmpty)
    }

    // MARK: - Photo qui sort sans geste

    func testAPhotoThatVanishesWhileSelectedClearsTheSelectionWithoutChoosingAnotherOne() async throws {
        await openCollection()
        pressRight()
        pressRight()
        let selected = try XCTUnwrap(model.selectedPhoto)
        try FileManager.default.removeItem(at: library.url(selected.relativePath))
        model.refresh()
        await waitUntil { self.model.libraryRun.activeRun == nil && self.grid.photos.count == self.memberPaths.count - 1 }
        await waitUntil { self.model.collectionLists.manualCollections.first?.missingCount == 1 }

        XCTAssertEqual(grid.photos.count, memberPaths.count - 1)
        XCTAssertNil(model.selectedPhotoID, "sélection vidée, sans en choisir une autre")
        XCTAssertNil(grid.selectedID)
        XCTAssertEqual(model.collectionLists.manualCollections.first?.missing.map(\.relativePath), [selected.relativePath])
        XCTAssertEqual(model.displayedPhotoCount, model.collectionLists.manualCollections.first?.presentCount)
    }
}
