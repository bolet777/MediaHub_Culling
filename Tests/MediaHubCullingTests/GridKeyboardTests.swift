import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Logique pure des flèches : indépendante de toute fenêtre.
final class GridMetricsTests: XCTestCase {
    func testWithoutSelectionAnyArrowChoosesTheFirstPhoto() {
        for move in [GridMove.left, .right, .up, .down] {
            XCTAssertEqual(GridMetrics.target(from: nil, move: move, count: 10, columns: 3), 0)
        }
    }

    func testEmptyGridHasNoTarget() {
        XCTAssertNil(GridMetrics.target(from: nil, move: .right, count: 0, columns: 3))
    }

    func testHorizontalMovesAreClamped() {
        XCTAssertEqual(GridMetrics.target(from: 0, move: .left, count: 10, columns: 3), 0)
        XCTAssertEqual(GridMetrics.target(from: 9, move: .right, count: 10, columns: 3), 9)
        XCTAssertEqual(GridMetrics.target(from: 4, move: .right, count: 10, columns: 3), 5)
    }

    func testVerticalMovesJumpByOneRow() {
        XCTAssertEqual(GridMetrics.target(from: 4, move: .down, count: 10, columns: 3), 7)
        XCTAssertEqual(GridMetrics.target(from: 4, move: .up, count: 10, columns: 3), 1)
        XCTAssertEqual(GridMetrics.target(from: 1, move: .up, count: 10, columns: 3), 1)
    }

    func testDownOnPartialLastRowGoesToLastPhoto() {
        // 10 photos sur 3 colonnes : la dernière ligne n'a qu'une photo (9).
        XCTAssertEqual(GridMetrics.target(from: 7, move: .down, count: 10, columns: 3), 9)
        XCTAssertEqual(GridMetrics.target(from: 9, move: .down, count: 10, columns: 3), 9)
    }

    func testColumnsFollowWidth() {
        XCTAssertEqual(GridMetrics.columns(forWidth: 0), 1)
        XCTAssertGreaterThan(GridMetrics.columns(forWidth: 1200), GridMetrics.columns(forWidth: 500))
    }

    func testItemHeightLeavesRoomForTheFileNameUnderThePhoto() {
        let width: CGFloat = 800
        let size = GridMetrics.itemSize(forWidth: width)
        let columns = CGFloat(GridMetrics.columns(forWidth: width))
        let available = max(width - 2 * GridMetrics.inset, GridMetrics.targetWidth)
        let side = floor((available - (columns - 1) * GridMetrics.spacing) / columns)
        let image = floor(side * 0.75)
        XCTAssertEqual(size.width, side)
        XCTAssertEqual(
            size.height,
            image + GridMetrics.noteBandGap + GridMetrics.fileNameHeight
                + GridMetrics.fileNameGap + GridMetrics.noteBandHeight
        )
    }

    func testItemHeightDropsTheFileNameBandWhenNamesAreHidden() {
        let width: CGFloat = 800
        let hidden = GridMetrics.itemSize(forWidth: width, showsFileNames: false)
        let shown = GridMetrics.itemSize(forWidth: width, showsFileNames: true)
        XCTAssertEqual(
            hidden.height,
            shown.height - GridMetrics.fileNameHeight - GridMetrics.fileNameGap
        )
    }
}

/// La grille dans une vraie fenêtre (hors écran, sans souris) : focus,
/// flèches et sélection telles que le clavier les atteint.
@MainActor
final class GridKeyboardTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var published: [Int64?] = []
    private var modelSelection: Int64?

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-grid-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.onSelectionChange = { [unowned self] id in
            published.append(id)
            modelSelection = id
        }
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    // MARK: Aides

    private func photos(_ count: Int, library: Int64 = 1) -> [Photo] {
        (0..<count).map { index in
            Photo(
                id: library * 1000 + Int64(index), libraryId: library,
                relativePath: "p/IMG_\(String(format: "%04d", index)).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    /// Ce que fait SwiftUI : redonner à la grille la sélection du modèle.
    private func render(_ photos: [Photo], library: Int64 = 1, token: Int = 0) {
        grid.apply(
            photos: photos, libraryID: library, rootURL: nil, thumbnails: thumbnails,
            selectedID: modelSelection, focusToken: token
        )
    }

    private func show(_ list: [Photo], library: Int64 = 1, token: Int = 0) {
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        render(list, library: library, token: token)
        grid.layoutSubtreeIfNeeded()
        settle()
    }

    /// Laisse passer les blocs différés (`DispatchQueue.main.async`).
    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private func press(_ move: GridMove, modifiers: NSEvent.ModifierFlags = []) {
        let code: UInt16
        switch move {
        case .left: code = 123
        case .right: code = 124
        case .down: code = 125
        case .up: code = 126
        }
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: code
        )!
        // Le clavier livre l'événement au premier répondeur de la fenêtre.
        window.firstResponder?.keyDown(with: event)
    }

    private func clickItem(_ index: Int) {
        let path = IndexPath(item: index, section: 0)
        grid.collectionView.selectionIndexPaths = [path]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [path])
    }

    // MARK: Focus

    func testGridHasKeyboardFocusRightAfterOpening() {
        show(photos(12))
        XCTAssertTrue(grid.hasFocus, "sans aucun clic, la grille doit recevoir les flèches")
        press(.right)
        XCTAssertEqual(published.last, 1000)
    }

    func testFocusReturnsAfterAFocusTokenChange() {
        show(photos(12))
        // Retour du panneau d'ajout : la fenêtre a remis le focus ailleurs.
        window.makeFirstResponder(nil)
        XCTAssertFalse(grid.hasFocus)
        render(photos(12), token: 1)
        settle()
        XCTAssertTrue(grid.hasFocus)
        press(.right)
        XCTAssertEqual(published.last, 1000)
    }

    func testSameFocusTokenDoesNotStealFocus() {
        show(photos(12), token: 3)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        window.contentView?.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        render(photos(12), token: 3)
        settle()
        XCTAssertFalse(grid.hasFocus, "une mise à jour sans nouveau jeton ne reprend pas le focus")
    }

    func testFocusSurvivesAClick() {
        show(photos(12))
        clickItem(4)
        XCTAssertEqual(published.last, 1004)
        press(.right)
        XCTAssertEqual(published.last, 1005)
        press(.down)
        let columns = GridMetrics.columns(forWidth: grid.collectionView.bounds.width)
        XCTAssertEqual(published.last, 1005 + Int64(min(columns, 12 - 1 - 5)))
    }

    func testFocusIsKeptOnLibraryChange() {
        show(photos(12, library: 1))
        press(.right)
        modelSelection = nil // le modèle efface la sélection au changement
        render(photos(5, library: 2), library: 2, token: 1)
        settle()
        XCTAssertTrue(grid.hasFocus)
        XCTAssertEqual(grid.photos.count, 5)
        XCTAssertNil(grid.selectedID)
        press(.right)
        XCTAssertEqual(published.last, 2000, "la première flèche choisit la première photo de la nouvelle bibliothèque")
    }

    // MARK: Flèches

    func testArrowsPublishSynchronouslyWithoutWaitingForARunLoopTurn() {
        show(photos(12))
        press(.right)
        press(.right)
        press(.right)
        // Aucun settle() : le modèle doit déjà refléter la troisième pression.
        XCTAssertEqual(modelSelection, 1002)
        XCTAssertEqual(published, [1000, 1001, 1002])
    }

    func testModifiedArrowsAreNotConsumed() {
        show(photos(12))
        press(.right)
        press(.right, modifiers: .command)
        XCTAssertEqual(modelSelection, 1000)
    }

    func testModelUpdatesBetweenPressesNeverUndoTheLatestArrow() {
        let list = photos(30)
        show(list)
        for step in 0..<20 {
            press(.right)
            // SwiftUI réévalue la vue après chaque changement du modèle.
            render(list)
            if step % 3 == 0 { settle() }
            XCTAssertEqual(modelSelection, 1000 + Int64(step), "sélection après la pression \(step + 1)")
            XCTAssertEqual(grid.selectedID, modelSelection, "la grille et le modèle doivent concorder")
        }
        XCTAssertEqual(published.count, 20, "une publication par pression, aucune pour les mises à jour du modèle")
    }

    func testTwentySuccessiveSelectionsMixingAllArrows() {
        let list = photos(30)
        show(list)
        let columns = GridMetrics.columns(forWidth: grid.collectionView.bounds.width)
        let script: [GridMove] = [
            .right, .right, .down, .right, .down, .left, .up, .right, .right, .right,
            .down, .down, .left, .left, .up, .right, .down, .right, .left, .up,
        ]
        var expected: Int?
        for (step, move) in script.enumerated() {
            press(move)
            render(list)
            expected = GridMetrics.target(from: expected, move: move, count: list.count, columns: columns)
            XCTAssertEqual(grid.selectedID, expected.map { list[$0].id }, "étape \(step + 1) (\(move))")
            XCTAssertEqual(modelSelection, grid.selectedID)
        }
    }

    func testPhotosArrivingDuringDiscoveryKeepTheSelection() {
        var list = photos(6)
        show(list)
        press(.right)
        press(.right)
        for extra in 6..<12 {
            list = photos(extra + 1)
            render(list)
        }
        XCTAssertEqual(grid.selectedID, 1001)
        XCTAssertEqual(published, [1000, 1001], "l'arrivée de photos ne change pas la sélection")
        press(.right)
        XCTAssertEqual(modelSelection, 1002)
    }

    func testSelectedPhotoRemovedByRescanClearsSelection() {
        show(photos(6))
        press(.right)
        press(.right)
        XCTAssertEqual(modelSelection, 1001)
        modelSelection = nil // le modèle abandonne la photo disparue
        render(photos(6).filter { $0.id != 1001 })
        XCTAssertNil(grid.selectedID)
        XCTAssertEqual(published.count, 2, "la mise à jour du modèle ne republie rien")
    }
}
