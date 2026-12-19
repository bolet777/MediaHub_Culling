import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 010 (T011, T017, T020, T023) : la comparaison sur le **modèle réel**, un catalogue et un dossier de photos
/// temporaires, et **la vraie fenêtre** (`LibraryWindow` montée hors écran). Les touches sont livrées au premier
/// répondeur de la fenêtre ; les clics sont des `NSEvent` remis directement à la vue. Aucune touche système
/// synthétique, aucune souris réelle, aucune bibliothèque réelle.
@MainActor
final class CompareModelTests: XCTestCase {
    private enum Key {
        static let space: UInt16 = 49, escape: UInt16 = 53, left: UInt16 = 123, right: UInt16 = 124, tab: UInt16 = 48
        static let p: UInt16 = 35, x: UInt16 = 7, u: UInt16 = 32, z: UInt16 = 6, c: UInt16 = 8
    }

    private var support: URL!
    private var preferencesName = ""
    private var library: TemporaryLibrary!
    private var model: AppModel!
    private var window: NSWindow!
    private var hosting: NSHostingView<AnyView>!
    private let photoCount = 12

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-compare-model-\(UUID().uuidString)")
        preferencesName = "culling-test-compare-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-compare-model")
        for index in 0..<photoCount {
            try library.addImage("p/IMG_\(String(format: "%02d", index)).jpg", width: 800, height: 600, shade: Double(index) / 20)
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

    private func findAll<T: NSView>(_ type: T.Type, in view: NSView? = nil) -> [T] {
        let view = view ?? window.contentView
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view?.subviews ?? [] { found += findAll(type, in: sub) }
        return found
    }

    private func grid() -> PhotoGridView? {
        let grid = findAll(PhotoGridView.self).first
        grid?.collectionView.windowIsMainAndActive = { _ in true }
        return grid
    }

    private func canvases() -> [ViewerCanvasView] {
        let all = findAll(ViewerCanvasView.self)
        all.forEach { $0.windowIsMainAndActive = { _ in true } }
        return all
    }

    private func activeCanvas() -> ViewerCanvasView? { canvases().first { $0.isActivePane } }
    private func inactiveCanvas() -> ViewerCanvasView? { canvases().first { !$0.isActivePane } }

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

    private func id(_ index: Int) -> Int64 { model.photos[index].id }

    /// Marque la photo `first` puis ouvre la comparaison avec `second`, avec la touche C, comme le clavier.
    private func compare(_ first: Int, _ second: Int) async {
        select(first)
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        press(Key.c, "c")
        select(second)
        await waitUntil { self.grid()?.selectedID == self.model.selectedPhotoID }
        press(Key.c, "c")
        await waitUntil { self.model.viewerSession.isComparing && self.activeCanvas()?.hasFocus == true && self.canvases().count == 2 }
    }

    private func mouseDown(on canvas: ViewerCanvasView, clickCount: Int = 1) {
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: NSPoint(x: 40, y: 40), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clickCount, pressure: 1
        )!
        canvas.mouseDown(with: event)
    }

    // MARK: Marque (US1)

    func testCMarksThenCAgainOnTheSamePhotoUnmarksAndNeverOpensTheSamePhotoTwice() async {
        select(3)
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        press(Key.c, "c")
        XCTAssertEqual(model.viewerSession.compareMark, id(3))
        XCTAssertFalse(model.viewerSession.isComparing)
        press(Key.c, "c")
        XCTAssertNil(model.viewerSession.compareMark, "C sur la photo déjà marquée retire la marque")
        XCTAssertFalse(model.viewerSession.isComparing, "jamais deux fois la même photo")
        XCTAssertNotNil(grid())
    }

    func testEscapeInTheGridCancelsTheMarkAndOtherwiseDoesNothing() async {
        select(2)
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        press(Key.escape)
        XCTAssertNil(model.viewerSession.compareMark)
        XCTAssertEqual(model.selectedPhotoID, id(2), "Échap sans marque ne fait rien")
        press(Key.c, "c")
        XCTAssertEqual(model.viewerSession.compareMark, id(2))
        press(Key.escape)
        XCTAssertNil(model.viewerSession.compareMark, "Échap annule la première photo marquée")
        XCTAssertEqual(model.selectedPhotoID, id(2), "et ne change ni la sélection ni la décision")
        XCTAssertTrue(model.decisionState.decisions.isEmpty)
    }

    func testMarkedPhotoIsClearedWhenItLeavesTheDisplayedGridOrTheScopeChanges() async throws {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Deux")
        model.submitCollectionDraft()
        let collectionID = try XCTUnwrap(model.collectionLists.manualCollections.first).id
        for index in [1, 2] {
            model.selectedPhotoID = id(index)
            model.addSelectedPhoto(toCollection: collectionID)
        }
        model.selectedPhotoID = nil
        await waitUntil { self.grid() != nil }
        select(5)
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        press(Key.c, "c")
        XCTAssertEqual(model.viewerSession.compareMark, id(5))
        model.selectManualCollection(id: collectionID)
        XCTAssertNil(model.viewerSession.compareMark, "la marque ne survit pas à un changement de vue")
        XCTAssertFalse(model.viewerSession.isComparing)
    }

    func testCIsRefusedUnderTheSameGuardAsTheDecisions() async throws {
        select(2)
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        let grid = try XCTUnwrap(self.grid())

        grid.collectionView.windowIsMainAndActive = { _ in false }
        press(Key.c, "c")
        XCTAssertNil(model.viewerSession.compareMark, "fenêtre non principale")
        grid.collectionView.windowIsMainAndActive = { _ in true }

        press(Key.c, "c", isRepeat: true)
        press(Key.c, "c", modifiers: .command)
        press(Key.c, "c", modifiers: .option)
        XCTAssertNil(model.viewerSession.compareMark, "répétition ou modificateur")

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        hosting.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        grid.collectionView.keyDown(with: NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: Key.c
        )!)
        XCTAssertNil(model.viewerSession.compareMark, "premier répondeur : un champ de saisie")
        field.removeFromSuperview()
        _ = window.makeFirstResponder(grid.collectionView)

        let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.beginSheet(sheet, completionHandler: nil)
        press(Key.c, "c")
        XCTAssertNil(model.viewerSession.compareMark, "feuille attachée")
        window.endSheet(sheet)

        press(Key.c, "c")
        XCTAssertEqual(model.viewerSession.compareMark, id(2), "la garde levée, C marque bien")
    }

    func testCWithoutASelectionDoesNothing() async {
        model.selectedPhotoID = nil
        await waitUntil { self.grid()?.hasFocus == true }
        press(Key.c, "c")
        XCTAssertNil(model.viewerSession.compareMark)
        model.markOrCompare()
        XCTAssertNil(model.viewerSession.compareMark)
    }

    // MARK: Ouverture et fermeture

    func testSecondCOpensTwoDistinctPhotosWithTheSecondActiveAndSelected() async {
        await compare(2, 6)
        XCTAssertTrue(model.viewerSession.isComparing)
        XCTAssertNil(model.viewerSession.compareMark, "la marque est consommée")
        XCTAssertEqual(model.comparison.photoID(of: .left), id(2))
        XCTAssertEqual(model.comparison.photoID(of: .right), id(6))
        XCTAssertEqual(model.comparison.active, .right)
        XCTAssertEqual(model.selectedPhotoID, id(6), "C2 : la photo active est la photo sélectionnée")
        XCTAssertTrue(model.comparison.showsTwoDistinctPhotos)
        XCTAssertNil(grid(), "la grille n'est plus dans la fenêtre : une seule vue porte le clavier")
        XCTAssertEqual(canvases().count, 2)
        XCTAssertEqual(canvases().filter { $0.isActivePane }.count, 1, "un seul volet actif")
        XCTAssertEqual(activeCanvas()?.hasFocus, true)
        XCTAssertEqual(inactiveCanvas()?.hasFocus, false, "un volet inactif ne porte pas le clavier")
    }

    func testCFromTheViewerOpensTheComparisonAndClosesTheViewer() async {
        select(1)
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        press(Key.c, "c")
        press(Key.space, " ")
        await waitUntil { self.model.viewerSession.isViewerOpen && self.canvases().first?.hasFocus == true }
        XCTAssertEqual(model.viewerSession.compareMark, id(1), "ouvrir la vue agrandie garde la marque")
        press(Key.right)
        press(Key.right)
        XCTAssertEqual(model.selectedPhotoID, id(3))
        press(Key.c, "c")
        await waitUntil { self.model.viewerSession.isComparing }
        XCTAssertTrue(model.viewerSession.isComparing)
        XCTAssertFalse(model.viewerSession.isViewerOpen)
        XCTAssertNil(model.viewer.photoID)
        XCTAssertEqual(model.comparison.photoID(of: .left), id(1))
        XCTAssertEqual(model.comparison.photoID(of: .right), id(3))
    }

    func testEscapeSpaceAndTheBackButtonCloseTheComparisonKeepTheActivePhotoAndGiveTheKeyboardBack() async {
        for closing in ["escape", "space", "button"] {
            await compare(1, 4)
            let token = model.gridFocusToken
            switch closing {
            case "escape": press(Key.escape)
            case "space": press(Key.space, " ")
            default: model.closeComparison()
            }
            await waitUntil { !self.model.viewerSession.isComparing && self.grid()?.hasFocus == true }
            XCTAssertFalse(model.viewerSession.isComparing, closing)
            XCTAssertEqual(grid()?.hasFocus, true, "\(closing) : le clavier est rendu à la grille")
            XCTAssertGreaterThan(model.gridFocusToken, token, closing)
            XCTAssertEqual(model.selectedPhotoID, id(4), "\(closing) : la photo active reste sélectionnée")
            XCTAssertNil(model.comparison.photoID(of: .left), "\(closing) : plus rien n'est tenu")
            XCTAssertNil(model.comparison.photoID(of: .right), closing)
            XCTAssertTrue(model.comparison.shared.budget.isEmpty, "\(closing) : tous les billets sont rendus")
            XCTAssertNil(model.viewerSession.compareMark, closing)
        }
    }

    func testEveryChangeOfViewOrSelectionClosesTheComparison() async throws {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Une")
        model.submitCollectionDraft()
        let collectionID = try XCTUnwrap(model.collectionLists.manualCollections.first).id
        model.selectedPhotoID = id(1)
        model.addSelectedPhoto(toCollection: collectionID)
        model.selectedPhotoID = nil
        await waitUntil { self.grid() != nil }

        await compare(1, 3)
        model.selectManualCollection(id: collectionID)
        XCTAssertFalse(model.viewerSession.isComparing, "entrée dans une collection")
        XCTAssertNil(model.comparison.photoID(of: .left))
        await waitUntil { self.grid() != nil }

        model.leaveCollection()
        await waitUntil { self.grid() != nil && self.model.displayedPhotos.count == self.photoCount }
        await compare(2, 5)
        model.selectedPhotoID = nil
        XCTAssertFalse(model.viewerSession.isComparing, "sélection vidée")
        XCTAssertTrue(model.comparison.shared.budget.isEmpty)
        await waitUntil { self.grid() != nil }

        await compare(2, 5)
        model.retry(libraryID: try XCTUnwrap(model.selectedLibraryID))
        XCTAssertFalse(model.viewerSession.isComparing, "relance de la bibliothèque")
        XCTAssertNil(model.viewerSession.compareMark)
        await waitUntil { self.model.photos.count == self.photoCount && self.grid() != nil }

        await compare(2, 5)
        model.shutDown()
        XCTAssertFalse(model.viewerSession.isComparing, "fermeture de la fenêtre")
        XCTAssertTrue(model.comparison.shared.budget.isEmpty)
    }

    // MARK: Volet actif, Tab, clic (US2)

    func testTabSwitchesTheActivePaneWhenTheKeyboardIsInTheComparisonAndSelectionFollows() async {
        await compare(2, 6)
        press(Key.tab)
        await waitUntil { self.model.comparison.active == .left && self.activeCanvas()?.hasFocus == true }
        XCTAssertEqual(model.comparison.active, .left)
        XCTAssertEqual(model.selectedPhotoID, id(2), "C2 : la sélection suit le volet actif")
        XCTAssertEqual(model.comparison.photoID(of: .right), id(6), "aucune photo ne change en changeant de volet")
        press(Key.tab, modifiers: .shift)
        await waitUntil { self.model.comparison.active == .right && self.activeCanvas()?.hasFocus == true }
        XCTAssertEqual(model.comparison.active, .right)
        XCTAssertEqual(model.selectedPhotoID, id(6))
    }

    func testControlTabIsLeftToTheSystemAndTabOutsideTheComparisonDoesNothingToIt() async throws {
        await compare(2, 6)
        press(Key.tab, modifiers: .control)
        XCTAssertEqual(model.comparison.active, .right, "Contrôle + Tab n'est jamais pris : il sort de la zone")
        // Un champ de saisie reçoit sa frappe : la comparaison ne la prend pas.
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        hosting.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        let canvas = try XCTUnwrap(activeCanvas())
        canvas.keyDown(with: NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "\t", charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: Key.tab
        )!)
        XCTAssertEqual(model.comparison.active, .right, "premier répondeur ailleurs : Tab ne change pas de volet")
        field.removeFromSuperview()
    }

    func testTabInTheGridIsNeverTakenByTheGrid() async {
        select(2)
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        press(Key.c, "c")
        press(Key.tab)
        XCTAssertEqual(model.viewerSession.compareMark, id(2), "Tab n'agit pas sur la marque")
        XCTAssertFalse(model.viewerSession.isComparing)
    }

    func testActivationClickChangesOnlyTheActivePaneNeverTheImageNorTheZoom() async throws {
        await compare(2, 6)
        let inactive = try XCTUnwrap(inactiveCanvas())
        let originBefore = inactive.origin
        let planBefore = inactive.plan
        let viewer = model.comparison.viewer(for: .left)
        let zoomBefore = viewer.isActualRequested
        mouseDown(on: inactive)
        await waitUntil { self.model.comparison.active == .left }
        XCTAssertEqual(model.comparison.active, .left)
        XCTAssertEqual(model.selectedPhotoID, id(2))
        XCTAssertEqual(viewer.isActualRequested, zoomBefore, "un clic d'activation ne change pas le zoom")
        XCTAssertEqual(inactive.origin.x, originBefore.x)
        XCTAssertEqual(inactive.origin.y, originBefore.y)
        XCTAssertEqual(inactive.plan.recenterToken, planBefore.recenterToken, "ni ne déplace l'image")
        // Un double-clic sur un volet inactif n'est pas un zoom non plus.
        let nowInactive = try XCTUnwrap(inactiveCanvas())
        mouseDown(on: nowInactive, clickCount: 2)
        XCTAssertFalse(model.comparison.viewer(for: .right).isActualRequested, "double-clic sur un volet inactif : jamais de zoom")
    }

    func testZoomKeyActsOnTheActivePaneOnlyAndAnInactivePaneIgnoresEveryKey() async throws {
        await compare(2, 6)
        await waitUntil { self.model.comparison.viewer(for: .right).fit != nil }
        let inactive = try XCTUnwrap(inactiveCanvas())
        inactive.keyDown(with: NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: "z", charactersIgnoringModifiers: "z", isARepeat: false, keyCode: Key.z
        )!)
        XCTAssertFalse(model.comparison.viewer(for: .left).isActualRequested, "un volet inactif ne zoome pas")
        XCTAssertFalse(model.comparison.viewer(for: .right).isActualRequested)
        press(Key.z, "z")
        XCTAssertTrue(model.comparison.viewer(for: .right).isActualRequested, "Z agit sur le volet actif")
        XCTAssertFalse(model.comparison.viewer(for: .left).isActualRequested, "l'autre volet ne change pas en silence")
    }

    // MARK: Navigation (US3)

    func testArrowsReplaceOnlyTheActivePaneSkipTheOtherPaneAndStopAtTheEnds() async {
        await compare(2, 4)
        press(Key.left) // 3
        XCTAssertEqual(model.comparison.photoID(of: .right), id(3))
        press(Key.left) // 2 est le volet gauche : on le saute
        XCTAssertEqual(model.comparison.photoID(of: .right), id(1), "la photo de l'autre volet est sautée, jamais dupliquée")
        XCTAssertEqual(model.comparison.photoID(of: .left), id(2), "l'autre volet n'est pas touché")
        XCTAssertEqual(model.selectedPhotoID, id(1))
        press(Key.left) // 0
        press(Key.left)
        XCTAssertEqual(model.comparison.photoID(of: .right), id(0), "s'arrête au début")
        XCTAssertTrue(model.comparison.showsTwoDistinctPhotos)
        for _ in 0..<(photoCount + 3) { press(Key.right) }
        XCTAssertEqual(model.comparison.photoID(of: .right), id(photoCount - 1), "s'arrête à la fin")
        XCTAssertEqual(model.comparison.photoID(of: .left), id(2))
        XCTAssertFalse(model.comparison.viewer(for: .right).isActualRequested, "la nouvelle photo s'ouvre ajustée")
    }

    func testArrowsDoNothingAndNeverDuplicateWhenNoOtherPhotoIsAvailable() async throws {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Deux")
        model.submitCollectionDraft()
        let collectionID = try XCTUnwrap(model.collectionLists.manualCollections.first).id
        for index in [4, 7] {
            model.selectedPhotoID = id(index)
            model.addSelectedPhoto(toCollection: collectionID)
        }
        model.selectedPhotoID = nil
        model.selectManualCollection(id: collectionID)
        await waitUntil { self.model.displayedPhotos.count == 2 && self.grid() != nil }
        await compare(0, 1)
        let left = model.comparison.photoID(of: .left), right = model.comparison.photoID(of: .right)
        press(Key.left)
        press(Key.right)
        press(Key.right)
        XCTAssertEqual(model.comparison.photoID(of: .left), left)
        XCTAssertEqual(model.comparison.photoID(of: .right), right, "aucune autre photo : les flèches ne font rien")
        XCTAssertTrue(model.comparison.showsTwoDistinctPhotos)
    }

    // MARK: Décisions (US3)

    func testDecisionsActOnTheActivePhotoOnlyAndChainedKeysEachOnTheirOwnPane() async {
        await compare(2, 6)
        // Plus vite que les écritures : X, Tab, P, Tab, U sans attendre.
        press(Key.x, "x")
        press(Key.tab)
        press(Key.p, "p")
        press(Key.tab)
        await waitUntil { self.model.decisionState.decisions.count == 2 }
        XCTAssertEqual(model.decisionState.decisions[id(6)], .reject, "X est allée à la photo active à ce moment : celle de droite")
        XCTAssertEqual(model.decisionState.decisions[id(2)], .keep, "P à celle de gauche, devenue active")
        press(Key.u, "u")
        await waitUntil { self.model.decisionState.decisions[id(6)] == nil }
        XCTAssertNil(model.decisionState.decisions[id(6)], "U efface la décision de la photo active (de nouveau à droite)")
        XCTAssertEqual(model.decisionState.decisions[id(2)], .keep, "l'autre n'est pas touchée")
        XCTAssertTrue(model.viewerSession.isComparing, "décider ne ferme pas la comparaison")
    }

    func testDecisionButtonsOfTheRightPanelActOnTheActivePhotoAndGiveTheKeyboardBack() async {
        await compare(2, 6)
        press(Key.tab)
        await waitUntil { self.model.comparison.active == .left }
        _ = window.makeFirstResponder(nil)
        model.decide(.maybe) // geste d'un bouton du panneau de droite
        await waitUntil { self.model.decisionState.decisions[self.id(2)] == .maybe && self.activeCanvas()?.hasFocus == true }
        XCTAssertEqual(model.decisionState.decisions[id(2)], .maybe)
        XCTAssertNil(model.decisionState.decisions[id(6)])
        XCTAssertEqual(activeCanvas()?.hasFocus, true, "le clavier revient au volet actif")
    }

    func testAFailedWriteShowsTheGridMessageAndMovesNothing() async throws {
        await compare(2, 6)
        try TestCatalog.rawExecute(
            "DROP TABLE cull_decision",
            at: support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
        )
        press(Key.x, "x")
        await waitUntil { self.model.decisionState.decisionError != nil }
        XCTAssertNotNil(model.decisionState.decisionError, "le message est celui de la grille")
        XCTAssertNil(model.notice, "sans alerte")
        XCTAssertTrue(model.viewerSession.isComparing)
        XCTAssertEqual(model.comparison.photoID(of: .left), id(2))
        XCTAssertEqual(model.comparison.photoID(of: .right), id(6), "rien ne bouge")
        XCTAssertEqual(model.comparison.active, .right)
    }

    func testAdvanceOptionNeverMovesTheComparisonKeepsItsValueAndActsAgainBackInTheGrid() async {
        model.setAdvanceAfterDecision(true)
        await compare(2, 6)
        press(Key.p, "p")
        press(Key.tab)
        press(Key.x, "x")
        await waitUntil { self.model.decisionState.decisions.count == 2 }
        XCTAssertEqual(model.comparison.photoID(of: .left), id(2), "aucune avance pendant la comparaison")
        XCTAssertEqual(model.comparison.photoID(of: .right), id(6))
        XCTAssertEqual(model.selectedPhotoID, id(2))
        XCTAssertTrue(model.presentation.advanceAfterDecision, "la valeur de l'option n'est pas modifiée")
        press(Key.escape)
        await waitUntil {
            !self.model.viewerSession.isComparing && self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID
        }
        XCTAssertTrue(model.presentation.advanceAfterDecision, "l'option est restaurée au retour à la grille")
        press(Key.p, "p")
        await waitUntil { self.model.selectedPhotoID == self.id(3) }
        XCTAssertEqual(model.selectedPhotoID, id(3), "au retour, l'option avance de nouveau")
    }

    func testSelectionChangedOutsideTheComparisonFollowsThePureRule() async {
        await compare(2, 6)
        model.selectedPhotoID = id(2) // l'autre volet
        XCTAssertEqual(model.comparison.active, .left, "sélectionner la photo de l'autre volet l'active")
        XCTAssertEqual(model.comparison.photoID(of: .right), id(6))
        model.selectedPhotoID = id(9) // une troisième photo
        XCTAssertEqual(model.comparison.photoID(of: .left), id(9), "remplace la photo du volet actif")
        XCTAssertEqual(model.comparison.photoID(of: .right), id(6))
        XCTAssertTrue(model.comparison.showsTwoDistinctPhotos)
        model.selectedPhotoID = nil
        XCTAssertFalse(model.viewerSession.isComparing)
    }

    // MARK: Libération (US4)

    func testClosingReleasesCanvasesControllersImagesAndBudget() async throws {
        await compare(2, 6)
        await waitUntil { self.model.comparison.left.fit != nil && self.model.comparison.right.fit != nil }
        weak var weakCanvas = canvases().first
        weak var weakImage = model.comparison.left.fit?.image.cgImage
        XCTAssertNotNil(weakCanvas)
        XCTAssertNotNil(weakImage)
        model.closeComparison()
        await waitUntil { self.grid() != nil }
        await waitUntil { weakCanvas == nil && weakImage == nil }
        XCTAssertNil(weakCanvas, "les surfaces de dessin sont libérées à la fermeture")
        XCTAssertNil(weakImage, "plus aucune image n'est tenue")
        XCTAssertNil(model.comparison.left.fit)
        XCTAssertNil(model.comparison.right.full)
        XCTAssertTrue(model.comparison.shared.budget.isEmpty)
    }

    func testComparisonGesturesOnlyEverWriteDecisionsAndNeverTouchTheFolder() async throws {
        let before = try library.snapshot()
        await compare(1, 3)
        press(Key.z, "z")
        await settle()
        press(Key.tab)
        press(Key.right)
        press(Key.p, "p")
        press(Key.escape)
        await waitUntil { self.grid() != nil && self.model.decisionState.decisions.count == 1 }
        XCTAssertEqual(model.decisionState.decisions.count, 1)
        XCTAssertEqual(try library.snapshot(), before, "le dossier de photos est identique (chemins et contenus)")
    }
}
