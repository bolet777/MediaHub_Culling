import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Offre de glissement de la grille, y compris les photos hors écran. Fenêtre hors écran.
@MainActor
final class PhotoDragGridTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var state = SelectionState.empty
    private var list: [Photo] = []
    private var began: PhotoDrag.Payload?

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory.appendingPathComponent("culling-drag-grid-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 220),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 220))
        grid.onSelectionGesture = { [unowned self] gesture in
            state = SelectionRules.apply(gesture, to: state, displayed: list.map(\.id))
            return state
        }
        grid.onPhotoDragBegan = { [unowned self] payload in began = payload }
        list = photos(30)
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    func testTheOfferIncludesSelectedPhotosThatAreOffscreen() {
        show()
        let visible = grid.collectionView.indexPathsForVisibleItems().count
        XCTAssertGreaterThan(visible, 0)
        XCTAssertLessThan(visible, list.count)
        state = SelectionRules.apply(.selectAll, to: .single(list[0].id), displayed: list.map(\.id))
        show()
        let offer = grid.makeDragOffer(for: list[0].id)
        XCTAssertEqual(offer?.photoIDs, list.map(\.id))
        XCTAssertEqual(state.order.count, list.count, "glisser une photo sélectionnée ne réduit pas la sélection")
        XCTAssertEqual(PhotoDragText.preview(offer?.count ?? 0), "30 photos")
        let image = PhotoDragImage.make(count: offer?.count ?? 0)
        XCTAssertGreaterThan(image.size.width, 40)
        XCTAssertNotNil(image.tiffRepresentation)
    }

    func testDraggingAnUnselectedPhotoSelectsOnlyThatPhoto() {
        show()
        state = SelectionState(order: [list[0].id, list[1].id, list[2].id], anchor: list[0].id)
        show()
        let offer = grid.makeDragOffer(for: list[8].id)
        XCTAssertEqual(offer?.photoIDs, [list[8].id])
        XCTAssertEqual(state, .single(list[8].id))
        XCTAssertEqual(PhotoDragText.preview(1), "1 photo")
    }

    func testADragPastTheThresholdCarriesTheSelectionAndAClickWithoutMovementDoesNot() {
        show()
        state = SelectionState(order: [list[0].id, list[1].id], anchor: list[0].id)
        show()
        drag(0, distance: 30)
        XCTAssertEqual(began?.photoIDs, [list[0].id, list[1].id])
        XCTAssertEqual(state.order, [list[0].id, list[1].id])

        began = nil
        click(4)
        XCTAssertNil(began, "un clic sans déplacement n'est pas un glissement")
        XCTAssertEqual(state, .single(list[4].id))
    }

    private func photos(_ count: Int) -> [Photo] {
        (0..<count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 4,
                relativePath: "p/IMG_\(String(format: "%04d", index)).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    private func show() {
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        grid.frame = NSRect(x: 0, y: 0, width: 760, height: 520)
        grid.apply(
            photos: list, libraryID: 4, rootURL: nil, thumbnails: thumbnails,
            selectedID: state.primary, selection: state, focusToken: 1, decisions: [:]
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(window.makeFirstResponder(grid.collectionView))
    }

    private func click(_ index: Int) {
        let point = windowPoint(index)
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 1,
            windowNumber: window.windowNumber, context: nil, eventNumber: index, clickCount: 1, pressure: 1
        )!
        grid.collectionView.mouseDown(with: event)
    }

    private func drag(_ index: Int, distance: CGFloat) {
        let point = windowPoint(index)
        let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 1,
            windowNumber: window.windowNumber, context: nil, eventNumber: 20, clickCount: 1, pressure: 1
        )!
        let moved = NSEvent.mouseEvent(
            with: .leftMouseDragged, location: NSPoint(x: point.x + distance, y: point.y), modifierFlags: [],
            timestamp: 2, windowNumber: window.windowNumber, context: nil, eventNumber: 21, clickCount: 1, pressure: 1
        )!
        let up = NSEvent.mouseEvent(
            with: .leftMouseUp, location: NSPoint(x: point.x + distance, y: point.y), modifierFlags: [],
            timestamp: 3, windowNumber: window.windowNumber, context: nil, eventNumber: 22, clickCount: 1, pressure: 1
        )!
        NSApp.postEvent(moved, atStart: false)
        NSApp.postEvent(up, atStart: false)
        grid.collectionView.mouseDown(with: down)
    }

    private func windowPoint(_ index: Int) -> NSPoint {
        let path = IndexPath(item: index, section: 0)
        let frame = grid.collectionView.collectionViewLayout!.layoutAttributesForItem(at: path)!.frame
        return grid.collectionView.convert(CGPoint(x: frame.midX, y: frame.midY), to: nil)
    }
}
