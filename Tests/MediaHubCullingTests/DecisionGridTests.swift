import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Pastille de décision de la grille, et défilement après un passage à la
/// suivante, sur le modèle réel, un catalogue et des dossiers temporaires, dans
/// une fenêtre hors écran. La fenêtre joue le rôle de SwiftUI : à chaque
/// changement du modèle, elle redonne ses valeurs à la grille. Les touches sont
/// livrées au premier répondeur de la fenêtre ; rien n'est envoyé au système.
@MainActor
final class DecisionGridTests: XCTestCase {
    private var folders: [TemporaryLibrary] = []
    private var support: URL!
    private var preferencesName = ""
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var model: AppModel!
    private var subscription: AnyCancellable?

    private let photoCount = 60

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-decision-grid-\(UUID().uuidString)")
        preferencesName = "culling-test-grid-preferences-\(UUID().uuidString)"
        for index in 0..<2 {
            let library = try TemporaryLibrary(prefix: "culling-decision-grid\(index)")
            for photo in 0..<photoCount {
                try library.addImage("p/IMG_\(String(format: "%03d", photo)).jpg", shade: Double(photo) / 80)
            }
            folders.append(library)
        }
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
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
        // SwiftUI redonne ses valeurs à la grille après chaque changement du modèle.
        subscription = model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.render() }
        }

        await model.add(folder: folders[0].root)
        await waitUntil { self.model.photos.count == self.photoCount }
        XCTAssertEqual(model.photos.count, photoCount)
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
        folders.forEach { $0.remove() }
        folders = []
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: Aides

    private func render() {
        guard let model, let libraryID = model.selectedLibraryID else { return }
        grid.apply(
            photos: model.photos, libraryID: libraryID, rootURL: model.selectedRoot,
            thumbnails: model.thumbnails, selectedID: model.selectedPhotoID,
            focusToken: model.gridFocusToken, decisions: model.decisionState.decisions
        )
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func cell(_ index: Int) -> PhotoItem? {
        grid.collectionView.item(at: IndexPath(item: index, section: 0)) as? PhotoItem
    }

    private var visibleIndices: [Int] {
        grid.collectionView.indexPathsForVisibleItems().map(\.item).sorted()
    }

    /// Photos de la première rangée complète, toutes affichées.
    private var firstVisible: [Int] { Array(visibleIndices.prefix(6)) }

    private static let keyCodes: [String: UInt16] = ["p": 35, "r": 15, "x": 7, "u": 32]

    /// Frappe d'une lettre, livrée au premier répondeur de la fenêtre.
    private func type(_ letter: String) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil,
            characters: letter, charactersIgnoringModifiers: letter, isARepeat: false,
            keyCode: Self.keyCodes[letter] ?? 0
        )!
        window.firstResponder?.keyDown(with: event)
    }

    private func press(arrow code: UInt16) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: code
        )!
        window.firstResponder?.keyDown(with: event)
    }

    /// Sélectionne une photo comme le ferait un clic, puis lui donne une décision.
    private func decide(_ action: DecisionAction, onPhoto index: Int) async {
        let id = model.photos[index].id
        grid.collectionView.selectionIndexPaths = [IndexPath(item: index, section: 0)]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [IndexPath(item: index, section: 0)])
        model.decide(action)
        await waitUntil { self.model.decisionState.decisions[id] == action.decision }
        await settle()
    }

    private func settle() async {
        try? await Task.sleep(nanoseconds: 60_000_000)
    }

    // MARK: - Une pastille par décision

    func testEachDecidedCellShowsItsOwnIndicatorAndUndecidedCellsShowNone() async {
        await decide(.keep, onPhoto: 0)
        await decide(.maybe, onPhoto: 1)
        await decide(.reject, onPhoto: 2)

        let keep = cell(0)?.decisionIndicator
        let maybe = cell(1)?.decisionIndicator
        let reject = cell(2)?.decisionIndicator
        XCTAssertEqual(keep?.symbol, "checkmark")
        XCTAssertEqual(maybe?.symbol, "clock")
        XCTAssertEqual(reject?.symbol, "xmark")
        XCTAssertEqual(keep?.accessibilityLabel, "Décision : Conservée")
        XCTAssertEqual(maybe?.accessibilityLabel, "Décision : À revoir")
        XCTAssertEqual(reject?.accessibilityLabel, "Décision : Rejetée")
        XCTAssertEqual(Set([keep, maybe, reject].compactMap(\.?.symbol)).count, 3, "trois symboles distincts : lisibles sans la couleur")
        XCTAssertFalse([keep, maybe, reject].compactMap(\.?.symbol).contains { $0.contains("trash") })

        for index in firstVisible where index > 2 {
            XCTAssertNil(cell(index)?.decisionIndicator, "photo \(index) : sans décision, aucune pastille")
        }
    }

    func testNoDecisionAndToReviewLookDifferentInTheGrid() async {
        await decide(.maybe, onPhoto: 4)
        XCTAssertNotNil(cell(4)?.decisionIndicator, "« À revoir » porte une pastille")
        XCTAssertNil(cell(5)?.decisionIndicator, "« Sans décision » n'en porte aucune")
        await decide(.clear, onPhoto: 4)
        XCTAssertNil(cell(4)?.decisionIndicator, "ramenée à « Sans décision » : plus de pastille")
    }

    func testChangingOneDecisionTouchesOnlyThatCell() async {
        let shown = firstVisible
        XCTAssertGreaterThanOrEqual(shown.count, 6)
        let target = shown[3]
        let before = shown.map { (cell($0)!.configurationCount, cell($0)!.decisionUpdateCount) }

        await decide(.keep, onPhoto: target)
        await decide(.reject, onPhoto: target)
        await decide(.clear, onPhoto: target)

        for (position, index) in shown.enumerated() {
            let item = cell(index)!
            XCTAssertEqual(item.configurationCount, before[position].0, "cellule \(index) : pas rechargée")
            if index == target {
                XCTAssertEqual(item.decisionUpdateCount, before[position].1 + 3, "cellule \(index) : trois changements de pastille")
            } else {
                XCTAssertEqual(item.decisionUpdateCount, before[position].1, "cellule \(index) : pastille intacte")
            }
        }
    }

    func testSelectionDoesNotChangeAnyIndicator() async {
        await decide(.keep, onPhoto: 0)
        await decide(.reject, onPhoto: 1)
        let before = firstVisible.map { cell($0)?.decisionIndicator }
        for _ in 0..<5 { press(arrow: 124) }      // flèche droite
        await settle()
        XCTAssertEqual(firstVisible.map { cell($0)?.decisionIndicator }, before)
    }

    // MARK: - Pastille, aperçu et modèle disent la même chose

    func testTheSelectedCellIndicatorMatchesTheDecisionTheModelReads() async {
        let pattern: [DecisionAction?] = [.keep, nil, .reject, .maybe, nil, .keep, .reject, nil]
        for (index, action) in pattern.enumerated() {
            if let action { await decide(action, onPhoto: index) }
        }
        // Retour en tête, puis parcours aux flèches : à chaque pas, la cellule
        // sélectionnée, le modèle et le texte de l'aperçu s'accordent.
        grid.collectionView.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [IndexPath(item: 0, section: 0)])
        for _ in 0..<pattern.count {
            await settle()
            let selected = try? XCTUnwrap(grid.selectedID)
            let index = model.photos.firstIndex { $0.id == selected }!
            XCTAssertEqual(model.selectedPhotoID, selected)
            XCTAssertEqual(cell(index)?.decisionIndicator?.symbol, model.selectedDecision?.action.symbol,
                           "cellule \(index) : pastille et décision du modèle")
            XCTAssertEqual(cell(index)?.decisionIndicator?.accessibilityLabel,
                           model.selectedDecision.map { "Décision : \(DecisionPanel.stateText($0))" })
            press(arrow: 124)
        }
    }

    func testKeyboardDecisionUpdatesTheSelectedCellOnly() async {
        press(arrow: 124)                          // première photo
        await settle()
        XCTAssertEqual(model.selectedPhotoID, model.photos[0].id)
        type("x")
        await waitUntil { self.model.decisionState.decisions.count == 1 }
        await settle()
        XCTAssertEqual(cell(0)?.decisionIndicator?.symbol, "xmark")
        XCTAssertNil(cell(1)?.decisionIndicator)
        type("u")
        await waitUntil { self.model.decisionState.decisions.isEmpty }
        await settle()
        XCTAssertNil(cell(0)?.decisionIndicator)
    }

    // MARK: - Cellules hors écran

    func testACellScrolledIntoViewShowsTheDecisionItWasGivenOffScreen() async {
        let far = 50
        XCTAssertFalse(visibleIndices.contains(far))
        // La photo lointaine est sélectionnée par le modèle (hors de la grille).
        model.selectedPhotoID = model.photos[far].id
        model.decide(.maybe)
        await waitUntil { self.model.decisionState.decisions.count == 1 }
        await settle()
        XCTAssertTrue(visibleIndices.contains(far), "la photo sélectionnée par le modèle est amenée à l'écran")
        XCTAssertEqual(cell(far)?.decisionIndicator?.symbol, "clock")
        // Une cellule voisine, sans décision, réutilisée ou non, n'a pas la pastille.
        XCTAssertNil(cell(far + 1)?.decisionIndicator)
        for index in visibleIndices where index != far { XCTAssertNil(cell(index)?.decisionIndicator, "photo \(index)") }
    }

    func testChangingLibraryNeverShowsTheOtherLibrarysIndicators() async throws {
        await decide(.keep, onPhoto: 0)
        await decide(.reject, onPhoto: 3)
        let first = try XCTUnwrap(model.selectedLibraryID)

        await model.add(folder: folders[1].root)       // mêmes noms de fichiers
        await waitUntil { self.model.photos.count == self.photoCount && self.model.selectedLibraryID != first }
        render()
        await settle()
        XCTAssertNotEqual(model.selectedLibraryID, first)
        for index in visibleIndices { XCTAssertNil(cell(index)?.decisionIndicator, "autre bibliothèque, photo \(index)") }

        model.select(libraryID: first)
        await waitUntil { self.model.decisionState.decisions.count == 2 }
        await settle()
        XCTAssertEqual(cell(0)?.decisionIndicator?.symbol, "checkmark")
        XCTAssertEqual(cell(3)?.decisionIndicator?.symbol, "xmark")
    }

    // MARK: - Passage à la suivante : sélection, défilement, clavier

    func testAdvanceScrollsTheNextPhotoIntoViewKeepsTheKeyboardAndTheIndicatorsInSync() async {
        model.setAdvanceAfterDecision(true)
        let last = visibleIndices.max()!
        let hidden = last + 1
        XCTAssertFalse(visibleIndices.contains(hidden))

        grid.collectionView.selectionIndexPaths = [IndexPath(item: last, section: 0)]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [IndexPath(item: last, section: 0)])
        type("p")
        await waitUntil { self.model.selectedPhotoID == self.model.photos[hidden].id }
        await settle()

        XCTAssertEqual(model.selectedPhotoID, model.photos[hidden].id, "photo suivante sélectionnée")
        XCTAssertEqual(grid.selectedID, model.photos[hidden].id, "la grille montre la même sélection")
        XCTAssertTrue(visibleIndices.contains(hidden), "la grille a défilé jusqu'à elle")
        XCTAssertEqual(model.selectedPhoto?.id, model.photos[hidden].id, "l'aperçu suit la sélection")
        XCTAssertNil(model.selectedDecision)
        XCTAssertEqual(cell(last)?.decisionIndicator?.symbol, "checkmark")
        XCTAssertNil(cell(hidden)?.decisionIndicator)
        XCTAssertTrue(grid.hasFocus, "le clavier reste à la grille")

        // Aucune relance de clic : un raccourci, puis une flèche, agissent aussitôt.
        type("x")
        await waitUntil { self.model.decisionState.decisions.count == 2 }
        await settle()
        XCTAssertEqual(cell(hidden)?.decisionIndicator?.symbol, "xmark")
        XCTAssertEqual(model.selectedPhotoID, model.photos[hidden + 1].id)
        press(arrow: 123)                            // flèche gauche
        await settle()
        XCTAssertEqual(model.selectedPhotoID, model.photos[hidden].id)
        XCTAssertEqual(model.selectedDecision, .reject)
        XCTAssertEqual(cell(hidden)?.decisionIndicator?.symbol, model.selectedDecision?.action.symbol)
    }

    func testAdvanceNeverScrollsWhenTheNextPhotoIsAlreadyVisibleAndNeverAfterClear() async {
        model.setAdvanceAfterDecision(true)
        grid.collectionView.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [IndexPath(item: 0, section: 0)])
        let origin = grid.contentView.bounds.origin
        type("r")
        await waitUntil { self.model.selectedPhotoID == self.model.photos[1].id }
        await settle()
        XCTAssertEqual(grid.contentView.bounds.origin, origin, "la photo suivante est déjà visible : pas de défilement")
        type("u")
        await settle()
        XCTAssertEqual(model.selectedPhotoID, model.photos[1].id, "« Sans décision » : la sélection ne bouge pas")
    }

    // MARK: - Erreur d'écriture : le message ne retient pas le clavier (FR-019)

    func testAfterAWriteErrorTheKeyboardKeepsActingOnTheGridWithoutAnyAlert() async throws {
        let database = support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
        model.setAdvanceAfterDecision(true)
        press(arrow: 124)                                   // première photo
        await settle()
        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block BEFORE INSERT ON cull_decision BEGIN SELECT RAISE(ABORT, 'écriture refusée'); END",
            at: database)

        type("p")
        await settle()
        XCTAssertNotNil(model.decisionState.decisionError, "message visible")
        XCTAssertNil(model.notice, "aucune alerte")
        XCTAssertNil(window.attachedSheet, "aucune feuille : les raccourcis ne sont pas suspendus")
        XCTAssertNil(NSApp.modalWindow)
        XCTAssertEqual(model.selectedPhotoID, model.photos[0].id, "pas d'avance")
        XCTAssertNil(cell(0)?.decisionIndicator, "la pastille reste celle du catalogue : aucune")
        XCTAssertTrue(grid.hasFocus, "le clavier reste à la grille")

        press(arrow: 124)                                   // une flèche agit aussitôt
        await settle()
        XCTAssertEqual(model.selectedPhotoID, model.photos[1].id)

        try TestCatalog.rawExecute("DROP TRIGGER test_block", at: database)
        type("x")                                           // le raccourci agit de nouveau, sans autre geste
        await waitUntil { self.model.decisionState.decisions.count == 1 }
        await settle()
        XCTAssertNil(model.decisionState.decisionError, "effacé par l'enregistrement réussi")
        XCTAssertEqual(cell(1)?.decisionIndicator?.symbol, "xmark")
        XCTAssertEqual(model.selectedPhotoID, model.photos[2].id, "l'avance reprend")
    }
}
