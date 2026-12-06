import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Le changement d'ordre révèle la photo principale déjà choisie, sans en choisir une autre.
@MainActor
final class LibraryPresentationGridTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-reveal-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 320),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 320))
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        grid.layoutSubtreeIfNeeded()
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    private func photos(_ count: Int = 40) -> [Photo] {
        (0 ..< count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 1,
                relativePath: String(format: "p/%04d.jpg", index), fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    private func show(_ photos: [Photo], selection: SelectionState, token: Int) {
        grid.apply(
            photos: photos, libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: selection.primary, selection: selection, focusToken: 0, revealToken: token
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private func frame(of id: Int64, in photos: [Photo]) -> NSRect? {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return nil }
        return grid.collectionView.collectionViewLayout?
            .layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
    }

    func testReversingScrollsTheSamePrimaryIntoViewAndDoesNotJumpWhenItIsAlreadyVisible() throws {
        let ascending = photos()
        let primary = ascending[0].id
        show(ascending, selection: .single(primary), token: 0)
        let origin = grid.contentView.bounds.origin
        XCTAssertEqual(origin.y, 0, accuracy: 0.5)

        show(ascending, selection: .single(primary), token: 1)
        XCTAssertEqual(grid.contentView.bounds.origin.y, origin.y, accuracy: 0.5, "déjà visible : l'écran ne bouge pas")

        let descending = Array(ascending.reversed())
        show(descending, selection: .single(primary), token: 2)
        let shown = try XCTUnwrap(frame(of: primary, in: descending))
        XCTAssertEqual(grid.selectedID, primary)
        XCTAssertTrue(grid.collectionView.visibleRect.contains(shown), "la même photo, désormais en fin de résultat, est révélée")
    }

    func testAnEmptySelectionStaysEmptyWhenTheOrderChanges() {
        let ascending = photos()
        show(ascending, selection: .empty, token: 0)
        show(Array(ascending.reversed()), selection: .empty, token: 1)
        XCTAssertTrue(grid.collectionView.selectionIndexPaths.isEmpty)
        XCTAssertNil(grid.selectedID)
    }
}
