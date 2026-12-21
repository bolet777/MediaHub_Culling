import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Menu contextuel AppKit de la grille, dans une fenêtre hors écran.
@MainActor
final class PhotoGridContextMenuTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var photos: [Photo]!
    private var state = SelectionState.empty

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-grid-context-menu-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        photos = (0..<8).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 7,
                relativePath: "p/IMG_\(String(format: "%04d", index)).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000),
                state: .unavailable
            )
        }
        grid.onSelectionGesture = { [unowned self] gesture in
            state = SelectionRules.apply(gesture, to: state, displayed: photos.map(\.id))
            return state
        }
        grid.findSimilarPhotosMenuTitle = { "Find Similar Photos" }
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        thumbnails = nil
        photos = nil
        try? FileManager.default.removeItem(at: cache)
    }

    func testMenuCapturesTheCellUnderTheRightClickNotTheSelection() throws {
        state = SelectionState(order: [photos[0].id, photos[1].id], anchor: photos[0].id)
        show()
        var received: Int64?
        grid.onFindSimilarPhotos = { received = $0 }

        let menu = try XCTUnwrap(grid.collectionView.menu(for: rightClick(on: 5)))
        XCTAssertEqual(menu.items.map(\.title), ["Find Similar Photos"])
        XCTAssertEqual(state.order, [photos[0].id, photos[1].id], "ouvrir le menu ne modifie pas la sélection")

        state = .single(photos[3].id)
        show()
        let item = try XCTUnwrap(menu.items.first)
        XCTAssertTrue(NSApp.sendAction(item.action!, to: item.target, from: item))
        XCTAssertEqual(received, photos[5].id, "la cible reste la cellule du clic droit")
        XCTAssertEqual(state, .single(photos[3].id), "la commande ne modifie pas la sélection")
    }

    func testMenuUsesTheBridgeTitleAndOnlyExistsOverACell() throws {
        show()
        grid.findSimilarPhotosMenuTitle = { "Structured title from bridge" }
        let menu = try XCTUnwrap(grid.collectionView.menu(for: rightClick(on: 2)))
        XCTAssertEqual(menu.items.first?.title, "Structured title from bridge")

        let local = NSPoint(x: 1, y: 1)
        XCTAssertNil(grid.collectionView.indexPathForItem(at: local))
        XCTAssertNil(grid.collectionView.menu(for: rightClick(at: local)))

        grid.findSimilarPhotosMenuTitle = { nil }
        XCTAssertNil(grid.collectionView.menu(for: rightClick(on: 2)))
    }

    func testRevealInFinderFollowsASeparatorAndTargetsTheRightClickedCell() throws {
        state = .single(photos[0].id)
        show()
        var revealed: Int64?
        grid.revealInFinderMenuTitleSource = { "Show in Finder" }
        grid.onRevealInFinder = { revealed = $0 }

        let menu = try XCTUnwrap(grid.collectionView.menu(for: rightClick(on: 4)))
        XCTAssertEqual(menu.items.map(\.title), ["Find Similar Photos", "", "Show in Finder"])
        XCTAssertTrue(menu.items[1].isSeparatorItem)
        let item = menu.items[2]
        XCTAssertTrue(NSApp.sendAction(item.action!, to: item.target, from: item))
        XCTAssertEqual(revealed, photos[4].id, "la cible est la cellule du clic droit")
        XCTAssertEqual(state, .single(photos[0].id), "la commande ne modifie pas la sélection")

        grid.findSimilarPhotosMenuTitle = { nil }
        let alone = try XCTUnwrap(grid.collectionView.menu(for: rightClick(on: 4)))
        XCTAssertEqual(alone.items.map(\.title), ["Show in Finder"], "sans « Semblables », pas de séparateur")
    }

    private func show() {
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        grid.apply(
            photos: photos, libraryID: 7, rootURL: nil, thumbnails: thumbnails,
            selectedID: state.primary, selection: state, focusToken: 1
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private func rightClick(on index: Int) -> NSEvent {
        let path = IndexPath(item: index, section: 0)
        let frame = grid.collectionView.collectionViewLayout!.layoutAttributesForItem(at: path)!.frame
        return rightClick(at: NSPoint(x: frame.midX, y: frame.midY))
    }

    private func rightClick(at localPoint: NSPoint) -> NSEvent {
        let point = grid.collectionView.convert(localPoint, to: nil)
        return NSEvent.mouseEvent(
            with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
        )!
    }
}
