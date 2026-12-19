import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 009 (T011, T021, T023) : la vue agrandie sur le **modèle réel**, un catalogue et un dossier de photos
/// temporaires, et **la vraie fenêtre** (`LibraryWindow` montée hors écran : barre latérale, grille ou vue agrandie,
/// panneau de droite).
/// Les touches sont livrées au premier répondeur de la fenêtre, comme le clavier le ferait ; aucune touche système
/// synthétique, aucune souris.
@MainActor
final class ViewerModelTests: XCTestCase {
    private enum Key {
        static let space: UInt16 = 49, escape: UInt16 = 53, left: UInt16 = 123, right: UInt16 = 124
        static let down: UInt16 = 125, up: UInt16 = 126
        static let p: UInt16 = 35, r: UInt16 = 15, x: UInt16 = 7, u: UInt16 = 32, z: UInt16 = 6
    }

    private var support: URL!
    private var preferencesName = ""
    private var library: TemporaryLibrary!
    private var model: AppModel!
    private var window: NSWindow!
    private var hosting: NSHostingView<AnyView>!
    private let photoCount = 30

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-viewer-model-\(UUID().uuidString)")
        preferencesName = "culling-test-viewer-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-viewer-model")
        for index in 0..<photoCount {
            try library.addImage("p/IMG_\(String(format: "%02d", index)).jpg", width: 800, height: 600, shade: Double(index) / 40)
        }
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        await model.start()?.value
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800), styleMask: [.titled, .resizable, .closable],
            backing: .buffered, defer: false
        )
        // Même racine que l'application : la vraie fenêtre de bibliothèque, taille minimale 1020 × 640.
        hosting = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == self.photoCount }
        await waitUntil { self.grid() != nil }
        hosting.layoutSubtreeIfNeeded()
        grid()?.layoutSubtreeIfNeeded()
        await waitUntil { !(self.grid()?.collectionView.indexPathsForVisibleItems().isEmpty ?? true) }
        XCTAssertEqual(model.photos.count, photoCount)
    }

    override func tearDown() async throws {
        if let attached = window?.attachedSheet { window.endSheet(attached) }
        model?.shutDown()
        window?.orderOut(nil)
        window = nil
        hosting = nil
        model = nil
        library?.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: Aides

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 8) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func settle(_ milliseconds: UInt64 = 120) async { try? await Task.sleep(nanoseconds: milliseconds * 1_000_000) }

    private func find<T: NSView>(_ type: T.Type, in view: NSView? = nil) -> T? {
        let view = view ?? window.contentView
        if let match = view as? T { return match }
        for sub in view?.subviews ?? [] { if let match = find(type, in: sub) { return match } }
        return nil
    }

    private func grid() -> PhotoGridView? {
        let grid = find(PhotoGridView.self)
        grid?.collectionView.windowIsMainAndActive = { _ in true }
        return grid
    }

    private func canvas() -> ViewerCanvasView? {
        let canvas = find(ViewerCanvasView.self)
        canvas?.windowIsMainAndActive = { _ in true }
        return canvas
    }

    private func press(_ code: UInt16, _ characters: String = "", modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: isRepeat, keyCode: code
        )!
        window.firstResponder?.keyDown(with: event)
    }

    private func select(_ index: Int) {
        model.selectedPhotoID = model.displayedPhotos[index].id
    }

    /// Ouvre avec Espace depuis la grille, comme le clavier.
    private func openFromTheGrid(at index: Int) async {
        select(index)
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        press(Key.space, " ")
        await waitUntil { self.model.viewerSession.isViewerOpen && self.canvas()?.hasFocus == true }
    }

    private func selectedIndex() -> Int? {
        model.selectedPhotoID.flatMap { id in model.displayedPhotos.firstIndex { $0.id == id } }
    }

    // MARK: Ouverture

    func testSpaceInTheGridOpensTheViewerOnTheSelectedPhotoInPlaceOfTheGrid() async {
        await openFromTheGrid(at: 4)
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        XCTAssertEqual(model.viewer.photoID, model.photos[4].id)
        XCTAssertNil(grid(), "la grille n'est plus dans la fenêtre : une seule vue porte le clavier")
        XCTAssertNotNil(canvas())
        XCTAssertEqual(model.selectedPhotoID, model.photos[4].id)
        XCTAssertEqual(model.viewerPosition?.position, 5)
        XCTAssertEqual(model.viewerPosition?.count, photoCount)
    }

    func testSpaceWithoutASelectionDoesNothing() async {
        model.selectedPhotoID = nil
        await waitUntil { self.grid()?.hasFocus == true }
        press(Key.space, " ")
        await settle()
        XCTAssertFalse(model.viewerSession.isViewerOpen)
        XCTAssertNotNil(grid())
    }

    func testOpeningWithoutASelectedPhotoOfTheDisplayedGridDoesNothing() {
        model.selectedPhotoID = nil
        model.openViewer()
        XCTAssertFalse(model.viewerSession.isViewerOpen)
        model.selectedPhotoID = 424_242
        model.openViewer()
        XCTAssertFalse(model.viewerSession.isViewerOpen, "une photo qui n'est pas dans la grille affichée ne s'ouvre pas")
    }

    func testSpaceIsRefusedUnderTheSameGuardAsTheDecisions() async throws {
        select(2)
        await waitUntil { self.grid()?.hasFocus == true }
        let grid = try XCTUnwrap(self.grid())

        // Fenêtre qui n'est pas la fenêtre principale de l'application active.
        grid.collectionView.windowIsMainAndActive = { _ in false }
        press(Key.space, " ")
        XCTAssertFalse(model.viewerSession.isViewerOpen, "fenêtre non principale")
        grid.collectionView.windowIsMainAndActive = { _ in true }

        // Touche répétée, Commande + Espace.
        press(Key.space, " ", isRepeat: true)
        press(Key.space, " ", modifiers: .command)
        XCTAssertFalse(model.viewerSession.isViewerOpen, "répétition ou modificateur")

        // Une zone de saisie est le premier répondeur : elle reçoit sa frappe, jamais la grille.
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        hosting.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        grid.collectionView.keyDown(with: NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: Key.space
        )!)
        XCTAssertFalse(model.viewerSession.isViewerOpen, "premier répondeur : un champ de saisie")
        field.removeFromSuperview()
        _ = window.makeFirstResponder(grid.collectionView)

        // Feuille attachée.
        let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.beginSheet(sheet, completionHandler: nil)
        press(Key.space, " ")
        XCTAssertFalse(model.viewerSession.isViewerOpen, "feuille attachée")
        window.endSheet(sheet)

        // Garde pure : panneau modal.
        let environment = DecisionShortcut.Environment(
            gridIsFirstResponder: true, windowIsMainAndActive: true, hasAttachedSheet: false, hasModalPanel: true, hasSelection: true
        )
        XCTAssertNil(DecisionShortcut.viewerKey(keyCode: Key.space, characters: " ", modifiers: [], isRepeat: false, environment: environment))

        // Et, la garde levée, Espace ouvre bien.
        press(Key.space, " ")
        XCTAssertTrue(model.viewerSession.isViewerOpen)
    }

    func testDoubleClickOnAThumbnailOpensIt() async throws {
        select(3)
        await waitUntil { self.grid()?.selectedID == self.model.selectedPhotoID }
        let grid = try XCTUnwrap(self.grid())
        let layout = try XCTUnwrap(grid.collectionView.collectionViewLayout)
        let frame = try XCTUnwrap(layout.layoutAttributesForItem(at: IndexPath(item: 3, section: 0))?.frame)
        grid.collectionView.openViewerAfterDoubleClick(at: NSPoint(x: frame.midX, y: frame.midY))
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        XCTAssertEqual(model.viewer.photoID, model.photos[3].id)
    }

    func testDoubleClickOutsideAnyThumbnailOrWithoutSelectionDoesNothing() async throws {
        select(3)
        await waitUntil { self.grid()?.selectedID == self.model.selectedPhotoID }
        let grid = try XCTUnwrap(self.grid())
        grid.collectionView.openViewerAfterDoubleClick(at: NSPoint(x: -20, y: -20))
        XCTAssertFalse(model.viewerSession.isViewerOpen)
        grid.collectionView.selectionIndexPaths = []
        let frame = try XCTUnwrap(grid.collectionView.collectionViewLayout?.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame)
        grid.collectionView.openViewerAfterDoubleClick(at: NSPoint(x: frame.midX, y: frame.midY))
        XCTAssertFalse(model.viewerSession.isViewerOpen, "sans photo sélectionnée, rien ne s'ouvre")
    }

    // MARK: Fermeture et retour

    func testEscapeSpaceAndTheBackButtonCloseAndGiveTheKeyboardBackToTheGrid() async {
        for closing in ["escape", "space", "button"] {
            await openFromTheGrid(at: 5)
            let token = model.gridFocusToken
            switch closing {
            case "escape": press(Key.escape)
            case "space": press(Key.space, " ")
            default: model.closeViewer()
            }
            await waitUntil { !self.model.viewerSession.isViewerOpen && self.grid()?.hasFocus == true }
            XCTAssertFalse(model.viewerSession.isViewerOpen, closing)
            XCTAssertNil(canvas(), closing)
            XCTAssertEqual(grid()?.hasFocus, true, "\(closing) : le clavier est rendu à la grille")
            XCTAssertGreaterThan(model.gridFocusToken, token, closing)
            XCTAssertEqual(model.selectedPhotoID, model.photos[5].id, "\(closing) : la photo vue en dernier reste sélectionnée")
            XCTAssertNil(model.viewer.photoID, "\(closing) : plus rien n'est tenu par la vue agrandie")
        }
    }

    func testClosingScrollsTheLastViewedPhotoIntoTheVisibleZoneOfTheNewGrid() async throws {
        await openFromTheGrid(at: 0)
        for _ in 0..<(photoCount - 1) { press(Key.right) }
        XCTAssertEqual(selectedIndex(), photoCount - 1)
        press(Key.escape)
        await waitUntil { !self.model.viewerSession.isViewerOpen && self.grid() != nil }
        let target = IndexPath(item: photoCount - 1, section: 0)
        await waitUntil { self.grid()?.collectionView.indexPathsForVisibleItems().contains(target) == true }
        let grid = try XCTUnwrap(self.grid())
        XCTAssertTrue(grid.collectionView.indexPathsForVisibleItems().contains(target), "la dernière photo vue est visible")
        XCTAssertEqual(grid.collectionView.selectionIndexPaths, [target], "et sélectionnée")
    }

    // MARK: Navigation

    func testArrowsStepThroughTheGridStopAtTheEndsAndUpDownDoNothing() async {
        await openFromTheGrid(at: 0)
        press(Key.left)
        XCTAssertEqual(selectedIndex(), 0, "s'arrête au début")
        press(Key.right); press(Key.right); press(Key.right)
        XCTAssertEqual(selectedIndex(), 3)
        XCTAssertEqual(model.viewer.photoID, model.photos[3].id, "la vue agrandie suit la sélection")
        press(Key.up); press(Key.down)
        XCTAssertEqual(selectedIndex(), 3, "↑ ↓ sans effet")
        press(Key.left)
        XCTAssertEqual(selectedIndex(), 2)
        for _ in 0..<(photoCount + 5) { press(Key.right) }
        XCTAssertEqual(selectedIndex(), photoCount - 1, "s'arrête à la fin")
        XCTAssertTrue(model.viewerSession.isViewerOpen)
    }

    func testNavigationFollowsTheDisplayedGridNeverAHiddenPhoto() async throws {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Sélection")
        model.submitCollectionDraft()
        let collectionID = try XCTUnwrap(model.collectionLists.manualCollections.first).id
        let members = [2, 7, 11]
        for index in members {
            model.selectedPhotoID = model.photos[index].id
            model.addSelectedPhoto(toCollection: collectionID)
        }
        model.selectedPhotoID = nil
        model.selectManualCollection(id: collectionID)
        await waitUntil { self.model.displayedPhotos.count == members.count && self.grid() != nil }
        XCTAssertEqual(model.displayedPhotos.count, members.count)

        await openFromTheGrid(at: 0)
        XCTAssertEqual(model.viewer.photoID, model.photos[2].id)
        press(Key.right)
        XCTAssertEqual(model.selectedPhotoID, model.photos[7].id, "la suivante de la grille affichée, pas celle de la bibliothèque")
        XCTAssertEqual(model.viewerPosition?.count, 3)
        press(Key.right)
        press(Key.right)
        XCTAssertEqual(model.selectedPhotoID, model.photos[11].id, "s'arrête à la dernière de la grille affichée")
        XCTAssertEqual(model.viewScope.activeCollectionID, collectionID, "ouvrir et naviguer ne changent pas la vue")
    }

    // MARK: Fermetures forcées

    func testEveryChangeOfViewOrSelectionClosesTheViewerWithoutChangingTheScope() async throws {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Sélection")
        model.submitCollectionDraft()
        let collectionID = try XCTUnwrap(model.collectionLists.manualCollections.first).id
        model.selectedPhotoID = model.photos[1].id
        model.addSelectedPhoto(toCollection: collectionID)
        model.selectedPhotoID = nil
        await waitUntil { self.grid() != nil }

        // Ouvrir ne change pas la vue (ViewScope inchangé).
        await openFromTheGrid(at: 1)
        XCTAssertNil(model.viewScope.activeCollectionID)
        press(Key.escape)
        await waitUntil { !self.model.viewerSession.isViewerOpen && self.grid() != nil }
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertEqual(model.displayedPhotoCount, photoCount)

        // Entrer dans une collection.
        await openFromTheGrid(at: 1)
        model.selectManualCollection(id: collectionID)
        XCTAssertFalse(model.viewerSession.isViewerOpen, "entrée dans une collection")
        XCTAssertNil(model.viewer.photoID)
        await waitUntil { self.grid() != nil }

        // En sortir.
        select(0)
        await waitUntil { self.grid()?.hasFocus == true }
        model.openViewer()
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        model.leaveCollection()
        XCTAssertFalse(model.viewerSession.isViewerOpen, "sortie de la collection")

        // Sélection vidée.
        await waitUntil { self.grid() != nil }
        select(2)
        model.openViewer()
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        model.selectedPhotoID = nil
        XCTAssertFalse(model.viewerSession.isViewerOpen, "sélection vidée")
        XCTAssertNil(model.viewer.photoID)

        // Relance de la bibliothèque affichée.
        await waitUntil { self.grid() != nil }
        select(2)
        model.openViewer()
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        model.retry(libraryID: try XCTUnwrap(model.selectedLibraryID))
        XCTAssertFalse(model.viewerSession.isViewerOpen, "changement de bibliothèque ou relance")

        // Fermeture de l'application.
        await waitUntil { self.model.photos.count == self.photoCount }
        select(2)
        model.openViewer()
        model.shutDown()
        XCTAssertFalse(model.viewerSession.isViewerOpen, "fermeture de la fenêtre")
    }

    // MARK: Décisions depuis la vue agrandie (T021, T022, T023)

    func testDecisionKeysActOnTheDisplayedPhotoAndChainedKeysEachOnTheirOwn() async {
        await openFromTheGrid(at: 3)
        let first = model.photos[3].id, second = model.photos[4].id, third = model.photos[5].id
        // Plus vite que les écritures : X, flèche droite, P, flèche droite, R — sans attendre entre deux.
        press(Key.x, "x")
        press(Key.right)
        press(Key.p, "p")
        press(Key.right)
        press(Key.r, "r")
        await waitUntil { self.model.decisionState.decisions.count == 3 }
        XCTAssertEqual(model.decisionState.decisions[first], .reject)
        XCTAssertEqual(model.decisionState.decisions[second], .keep)
        XCTAssertEqual(model.decisionState.decisions[third], .maybe)
        XCTAssertEqual(model.selectedPhotoID, third)
        XCTAssertEqual(model.viewer.photoID, third)
        XCTAssertTrue(model.viewerSession.isViewerOpen, "décider ne ferme pas la vue")
        press(Key.u, "u")
        await waitUntil { self.model.decisionState.decisions[third] == nil }
        XCTAssertNil(model.decisionState.decisions[third], "U efface la décision de la photo affichée")
        XCTAssertEqual(model.decisionState.decisions[first], .reject, "les autres ne bougent pas")
    }

    func testAutomaticAdvanceFollowsTheExistingRuleFromTheViewer() async {
        model.setAdvanceAfterDecision(true)
        await openFromTheGrid(at: 0)
        press(Key.p, "p")
        await waitUntil { self.selectedIndex() == 1 }
        XCTAssertEqual(selectedIndex(), 1, "après P, photo suivante")
        XCTAssertEqual(model.viewer.photoID, model.photos[1].id)
        XCTAssertFalse(model.viewer.isActualRequested, "la photo suivante est ouverte en mode ajusté")
        press(Key.u, "u")
        await settle()
        XCTAssertEqual(selectedIndex(), 1, "U n'avance jamais")
        press(Key.x, "x")
        await waitUntil { self.selectedIndex() == 2 }
        XCTAssertEqual(selectedIndex(), 2)
        press(Key.r, "r")
        await waitUntil { self.selectedIndex() == 3 }
        XCTAssertEqual(selectedIndex(), 3)
        await waitUntil { self.model.decisionState.decisions.count == 3 }
        XCTAssertEqual(model.decisionState.decisions[model.photos[0].id], .keep)
        XCTAssertEqual(model.decisionState.decisions[model.photos[1].id], .reject, "X a été appliquée à la photo 1, affichée à ce moment")
        XCTAssertEqual(model.decisionState.decisions[model.photos[2].id], .maybe, "R à la photo 2")
    }

    func testNoAdvanceOnTheLastPhotoWhenTheOptionIsOffOrOnAFailedWrite() async throws {
        // Option désactivée : la vue reste.
        await openFromTheGrid(at: 0)
        press(Key.p, "p")
        await settle()
        XCTAssertEqual(selectedIndex(), 0, "option désactivée")
        press(Key.escape)
        await waitUntil { self.grid() != nil }

        // Dernière photo, option active : la vue reste.
        model.setAdvanceAfterDecision(true)
        await openFromTheGrid(at: photoCount - 1)
        press(Key.p, "p")
        await settle()
        XCTAssertEqual(selectedIndex(), photoCount - 1, "dernière photo")
        XCTAssertTrue(model.viewerSession.isViewerOpen)

        // Écriture en échec : ni avance ni alerte, le message est celui de la grille.
        press(Key.escape)
        await waitUntil { self.grid() != nil }
        await openFromTheGrid(at: 2)
        try TestCatalog.rawExecute("DROP TABLE cull_decision", at: support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName))
        press(Key.x, "x")
        await settle()
        XCTAssertEqual(selectedIndex(), 2, "pas d'avance sur un échec d'écriture")
        XCTAssertNotNil(model.decisionState.decisionError)
        XCTAssertNil(model.notice, "sans alerte")
        XCTAssertTrue(model.viewerSession.isViewerOpen)
    }

    func testDecisionButtonsOfTheRightPanelGiveTheKeyboardBackToTheViewer() async {
        await openFromTheGrid(at: 2)
        _ = window.makeFirstResponder(nil)
        XCTAssertEqual(canvas()?.hasFocus, false)
        model.decide(.keep) // geste d'un bouton du panneau de droite
        await waitUntil { self.canvas()?.hasFocus == true }
        XCTAssertEqual(canvas()?.hasFocus, true, "le clavier revient à la vue qui l'avait")
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        press(Key.z, "z")
        XCTAssertTrue(model.viewer.isActualRequested || model.viewer.notice != nil, "Z répond de nouveau")
    }

    func testClosingReleasesTheCanvasTheControllerAndEveryImage() async throws {
        await openFromTheGrid(at: 6)
        await waitUntil { self.model.viewer.fit != nil }
        weak var weakCanvas = canvas()
        weak var weakImage = model.viewer.fit?.image.cgImage
        XCTAssertNotNil(weakCanvas)
        XCTAssertNotNil(weakImage)
        model.closeViewer()
        await waitUntil { self.grid() != nil }
        await waitUntil { weakCanvas == nil && weakImage == nil }
        XCTAssertNil(weakCanvas, "la surface de dessin est libérée à la fermeture")
        XCTAssertNil(weakImage, "plus aucune image n'est tenue : ni contrôleur, ni vue (SC-006)")
        XCTAssertNil(model.viewer.fit)
        XCTAssertNil(model.viewer.full)
        XCTAssertNil(model.viewer.provisional)
    }

    func testViewerGesturesOnlyEverWriteDecisionsAndNeverTouchTheFolder() async throws {
        let before = try library.snapshot()
        await openFromTheGrid(at: 1)
        press(Key.z, "z")
        await waitUntil { self.model.viewer.level == .actual || self.model.viewer.notice != nil }
        press(Key.z, "z")
        press(Key.right)
        press(Key.p, "p")
        press(Key.left)
        press(Key.escape)
        await waitUntil { self.grid() != nil && self.model.decisionState.decisions.count == 1 }
        XCTAssertEqual(model.decisionState.decisions.count, 1)
        XCTAssertEqual(try library.snapshot(), before, "le dossier de photos est identique (chemins et contenus)")
    }
}
