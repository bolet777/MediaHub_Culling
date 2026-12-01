import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Après chaque flèche, la photo sélectionnée est entièrement dans la zone
/// visible de la grille, y compris quand la flèche franchit le bord visible.
///
/// Fenêtre hors écran, événements livrés au premier répondeur : ce test prouve
/// le comportement du code de la grille, **pas** le comportement de la vraie
/// fenêtre au clavier du système, qui reste un essai manuel.
@MainActor
final class GridScrollTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var selection: Int64?
    private let count = 60

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-scroll-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.onSelectionChange = { [unowned self] in selection = $0 }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        render()
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    private func photos() -> [Photo] {
        (0..<count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 1,
                relativePath: "p/IMG_\(String(format: "%04d", index)).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    /// Ce que fait SwiftUI : redonner à la grille la sélection du modèle.
    private func render() {
        grid.apply(
            photos: photos(), libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: selection, focusToken: 0
        )
    }

    private func press(_ code: UInt16) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: code
        )!
        window.firstResponder?.keyDown(with: event)
        render()
    }

    private var selectedIndex: Int? { selection.map { Int($0 - 1000) } }

    /// La cellule sélectionnée tient entièrement dans la zone visible.
    private func assertSelectionIsVisible(_ context: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let index = selectedIndex,
              let frame = grid.collectionView.collectionViewLayout?
                  .layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
        else { return XCTFail("aucune sélection (\(context))", file: file, line: line) }
        let visible = grid.collectionView.visibleRect
        XCTAssertTrue(
            visible.contains(frame),
            "\(context) : photo \(index) en \(frame) hors de la zone visible \(visible)", file: file, line: line
        )
    }

    private var columns: Int { GridMetrics.columns(forWidth: grid.collectionView.bounds.width) }

    func testDownArrowKeepsTheSelectionVisibleAcrossTheBottomEdgeAndUpArrowBackAcrossTheTopEdge() {
        press(124)                                   // première photo
        let rows = (count - 1) / columns
        var crossed = false
        for step in 1...rows {
            press(125)                               // flèche bas
            assertSelectionIsVisible("bas, rangée \(step)")
            if grid.contentView.bounds.origin.y > 0 { crossed = true }
        }
        XCTAssertTrue(crossed, "le test franchit bien le bord inférieur de la zone visible")
        XCTAssertEqual(selectedIndex, columns * rows)
        for step in 1...rows {
            press(126)                               // flèche haut
            assertSelectionIsVisible("haut, rangée \(step)")
        }
        XCTAssertEqual(selectedIndex, 0)
        XCTAssertEqual(grid.contentView.bounds.origin.y, 0, accuracy: 0.5, "retour en tête de grille")
    }

    func testRightArrowKeepsTheSelectionVisibleOneByOneAcrossTheWholeGridAndLeftArrowBack() {
        press(124)
        for step in 1..<count {
            press(124)
            assertSelectionIsVisible("droite, pas \(step)")
        }
        XCTAssertEqual(selectedIndex, count - 1)
        for step in 1..<count {
            press(123)
            assertSelectionIsVisible("gauche, pas \(step)")
        }
        XCTAssertEqual(selectedIndex, 0)
    }

    func testSelectionPlacedByTheModelFarFromTheViewIsBroughtIntoView() {
        selection = 1000 + 55
        render()
        assertSelectionIsVisible("sélection du modèle")
        selection = 1000 + 2
        render()
        assertSelectionIsVisible("retour en haut")
    }

    func testScrollingBecauseOfPhotosArrivingDoesNotMoveTheView() {
        press(124)
        for _ in 0..<12 { press(125) }
        let origin = grid.contentView.bounds.origin
        grid.apply(
            photos: Array(photos().dropFirst(2)), libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: selection, focusToken: 0
        )
        XCTAssertEqual(grid.contentView.bounds.origin, origin, "un décalage d'indice ne fait pas défiler")
    }
}
