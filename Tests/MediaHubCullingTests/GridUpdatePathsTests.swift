import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 012, T010 : les **trois chemins** de `PhotoGridView.update(to:)` (cellules, rechargement complet, rien) sur la
/// vraie grille hors écran. Sélection multiple, photo principale, origine de la zone visible, cellule ↔ photo, aucune
/// publication de sélection pendant `apply`. Les cas « ordre inversé » et « état modifié » de
/// `GridReloadCharacterizationTests` restent verts sans changement d'assertion.
@MainActor
final class GridUpdatePathsTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var published = 0

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory.appendingPathComponent("culling-grid-paths-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.collectionView.windowIsMainAndActive = { _ in true }
        grid.onSelectionChange = { [unowned self] _ in published += 1 }
        grid.onSelectionGesture = { _ in .empty }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    // MARK: Aides

    private func photo(_ id: Int64, state: PhotoState = .unavailable) -> Photo {
        Photo(id: id, libraryId: 1, relativePath: "p/IMG_\(id).jpg", fileExtension: "jpg", byteSize: 10 + id,
              modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: state)
    }

    private func photos(_ ids: [Int64]) -> [Photo] { ids.map { photo($0) } }

    private func apply(_ list: [Photo], state: SelectionState) {
        grid.apply(photos: list, libraryID: 1, rootURL: nil, thumbnails: thumbnails, selectedID: state.primary,
                   selection: state, focusToken: 0, decisions: [:])
        grid.layoutSubtreeIfNeeded()
    }

    private func settle() {
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private func selectedIDs() -> Set<Int64> {
        Set(grid.collectionView.selectionIndexPaths.compactMap { $0.item < grid.photos.count ? grid.photos[$0.item].id : nil })
    }

    private func scroll(toY y: CGFloat) {
        grid.contentView.scroll(to: NSPoint(x: 0, y: y))
        grid.reflectScrolledClipView(grid.contentView)
        settle()
    }

    private func item(_ index: Int) -> PhotoItem? {
        grid.collectionView.item(at: IndexPath(item: index, section: 0)) as? PhotoItem
    }

    private func assertVisibleCellsShowTheirPhotos(_ ids: [Int64], file: StaticString = #filePath, line: UInt = #line) {
        for path in grid.collectionView.indexPathsForVisibleItems() {
            guard let cell = item(path.item) else { continue }
            XCTAssertEqual(cell.view.toolTip, "p/IMG_\(ids[path.item]).jpg", "cellule \(path.item)", file: file, line: line)
        }
    }

    private let baseIDs: [Int64] = (0 ..< 400).map { 1000 + Int64($0) }

    private func selection(of ids: [Int64]) -> SelectionState {
        let chosen = stride(from: 1, to: ids.count, by: 4).prefix(100).map { ids[$0] }.reversed().map { $0 }
        return SelectionState(order: chosen, anchor: chosen.first)
    }

    // MARK: Tests

    func testMoreChangesThanTheBoundReloadEverythingAndKeepSelectionPrimaryAndScroll() {
        XCTAssertEqual(PhotoGridView.maximumIndividualCellChanges, 2_000)
        let state = selection(of: baseIDs)
        apply(photos(baseIDs), state: state)
        settle()
        scroll(toY: 1200)
        let origin = grid.contentView.bounds.origin.y

        // 2 100 photos de plus, au milieu : au-delà de la borne, donc rechargement complet.
        let added = (0 ..< 2_100).map { 50_000 + Int64($0) }
        var grown = baseIDs
        grown.insert(contentsOf: added, at: 390)
        apply(photos(grown), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), grown)
        XCTAssertEqual(selectedIDs(), state.ids, "toute la sélection multiple est reposée")
        XCTAssertEqual(grid.collectionView.selectionIndexPaths.count, 100)
        XCTAssertEqual(grid.selectedID, state.primary, "la principale est conservée")
        XCTAssertEqual(grid.contentView.bounds.origin.y, origin, accuracy: 0.5, "le défilement ne bouge pas")
        assertVisibleCellsShowTheirPhotos(grown)

        // Et retour : 2 100 retraits, au-delà de la borne.
        apply(photos(baseIDs), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), baseIDs)
        XCTAssertEqual(selectedIDs(), state.ids)
        XCTAssertEqual(grid.selectedID, state.primary)
        assertVisibleCellsShowTheirPhotos(baseIDs)
        XCTAssertEqual(published, 0)
    }

    func testChangesWithinTheBoundStayCellByCellAndKeepTheOtherCellsObjects() {
        let state = selection(of: baseIDs)
        apply(photos(baseIDs), state: state)
        settle()
        let visible = grid.collectionView.indexPathsForVisibleItems().map(\.item).filter { $0 < 20 }.sorted()
        let identities = visible.map { item($0).map(ObjectIdentifier.init) }
        var grown = baseIDs
        grown.insert(contentsOf: (0 ..< 5).map { 70_000 + Int64($0) }, at: 300)
        apply(photos(grown), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), grown)
        XCTAssertEqual(visible.map { item($0).map(ObjectIdentifier.init) }, identities, "aucun rechargement complet : cellules conservées")
        XCTAssertEqual(selectedIDs(), state.ids)
        XCTAssertEqual(grid.selectedID, state.primary)
    }

    func testReversedOrderWithScrollKeepsEveryCellOnItsPhotoAndTheSelectionAndTheOrigin() {
        let state = selection(of: baseIDs)
        apply(photos(baseIDs), state: state)
        settle()
        scroll(toY: 1200)
        let origin = grid.contentView.bounds.origin.y
        let reversed = Array(baseIDs.reversed())
        apply(photos(reversed), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), reversed)
        XCTAssertEqual(selectedIDs(), state.ids)
        XCTAssertEqual(grid.selectedID, state.primary)
        XCTAssertEqual(grid.contentView.bounds.origin.y, origin, accuracy: 0.5)
        assertVisibleCellsShowTheirPhotos(reversed)
        XCTAssertEqual(published, 0)
    }

    func testAMovedPhotoAndAChangedStateAtOnceReloadWithoutShowingTheWrongPhoto() {
        let state = selection(of: baseIDs)
        apply(photos(baseIDs), state: state)
        settle()
        var list = photos(baseIDs)
        let moved = list.remove(at: 3)
        list.insert(moved, at: 30)
        list[0] = photo(baseIDs[0], state: .unreadable)
        apply(list, state: state)
        settle()
        XCTAssertEqual(grid.photos, list)
        XCTAssertEqual(selectedIDs(), state.ids)
        XCTAssertEqual(item(0)?.view.alphaValue, 1)
        assertVisibleCellsShowTheirPhotos(list.map(\.id))
    }

    func testADuplicateIdentifierNeitherCrashesNorStopsTheGrid() {
        let state = SelectionState.single(baseIDs[1])
        apply(photos(baseIDs), state: state)
        settle()
        var withDuplicate = baseIDs
        withDuplicate.insert(baseIDs[5], at: 10)
        apply(photos(withDuplicate), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), withDuplicate)
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), withDuplicate.count)
        apply(photos(baseIDs), state: state)
        settle()
        XCTAssertEqual(grid.photos.map(\.id), baseIDs)
        XCTAssertEqual(grid.selectedID, baseIDs[1])
    }

    func testAnUnchangedListLeavesEveryCellAlone() {
        let state = selection(of: baseIDs)
        apply(photos(baseIDs), state: state)
        settle()
        let visible = grid.collectionView.indexPathsForVisibleItems().map(\.item).sorted()
        let identities = visible.map { item($0).map(ObjectIdentifier.init) }
        let counts = visible.map { item($0)?.configurationCount ?? -1 }
        apply(photos(baseIDs), state: state)
        settle()
        XCTAssertEqual(visible.map { item($0).map(ObjectIdentifier.init) }, identities)
        XCTAssertEqual(visible.map { item($0)?.configurationCount ?? -1 }, counts)
        XCTAssertEqual(selectedIDs(), state.ids)
    }
}
