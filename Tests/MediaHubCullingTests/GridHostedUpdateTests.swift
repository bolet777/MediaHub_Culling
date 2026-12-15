import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 064 — caractérisations F2 dans l'hôte SwiftUI réel : `PhotoGrid` (NSViewRepresentable) monté dans un
/// `NSHostingView`, mis à jour par des propriétés publiées. Les trois chemins de mise à jour, le passage en liste
/// combiné à un diff de données, et le menu « Semblables » en liste après un changement de largeur.
@MainActor
private final class HostedUpdateState: ObservableObject {
    @Published var photos: [Photo] = []
    @Published var selection: SelectionState = .empty
    @Published var decisions: [Int64: PhotoDecision] = [:]
    @Published var noteKeys: [Int64: Int] = [:]
    @Published var displayMode: LibraryDisplayMode = .thumbnails
    var similarRequests: [Int64] = []

    var selected: Int64? {
        get { selection.primary }
        set { selection = .single(newValue) }
    }
}

private struct HostedUpdateRoot: View {
    @ObservedObject var state: HostedUpdateState
    let thumbnails: ThumbnailLoader

    var body: some View {
        PhotoGrid(
            photos: state.photos, libraryID: 1, rootURL: nil, thumbnails: thumbnails, focusToken: 0,
            decisions: state.decisions, noteKeys: state.noteKeys, selection: state.selection,
            displayMode: state.displayMode,
            selectedID: Binding(get: { state.selected }, set: { state.selected = $0 }),
            onDecision: { _ in },
            onSelectionGesture: { gesture in
                state.selection = SelectionRules.apply(gesture, to: state.selection, displayed: state.photos.map(\.id))
                return state.selection
            },
            findSimilarPhotosMenuTitle: { "Find Similar Photos" },
            onFindSimilarPhotos: { state.similarRequests.append($0) }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@MainActor
final class GridHostedUpdateTests: XCTestCase {
    private var window: NSWindow!
    private var hosting: NSHostingView<HostedUpdateRoot>!
    private var state: HostedUpdateState!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-hosted-update-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        state = HostedUpdateState()
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        hosting = nil
        state = nil
        try? FileManager.default.removeItem(at: cache)
    }

    // MARK: Aides

    private func photo(_ id: Int64) -> Photo {
        Photo(
            id: id, libraryId: 1, relativePath: "p/IMG_\(id).jpg", fileExtension: "jpg",
            byteSize: 10 + id, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
        )
    }

    private func mount(ids: [Int64], width: CGFloat = 900, mode: LibraryDisplayMode = .thumbnails) -> PhotoGridView? {
        state.photos = ids.map(photo)
        state.displayMode = mode
        hosting = NSHostingView(rootView: HostedUpdateRoot(state: state, thumbnails: thumbnails))
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        pump()
        return findGrid(in: hosting)
    }

    /// Même pompe que `GridAnchorHostedTests` : disposition SwiftUI, affichage, tour de boucle.
    private func pump() {
        for _ in 0..<3 {
            hosting.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
    }

    private func findGrid(in view: NSView) -> PhotoGridView? {
        if let grid = view as? PhotoGridView { return grid }
        for sub in view.subviews { if let found = findGrid(in: sub) { return found } }
        return nil
    }

    private func cell(_ grid: PhotoGridView, _ index: Int) -> NSCollectionViewItem? {
        grid.collectionView.item(at: IndexPath(item: index, section: 0))
    }

    private func frame(_ grid: PhotoGridView, _ index: Int) -> NSRect? {
        grid.collectionView.collectionViewLayout?
            .layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
    }

    private func collectionSelection(_ grid: PhotoGridView) -> Set<Int64> {
        Set(grid.collectionView.selectionIndexPaths.compactMap { path in
            path.item < grid.photos.count ? grid.photos[path.item].id : nil
        })
    }

    private func assertCellsShowTheirPhotos(_ grid: PhotoGridView, file: StaticString = #filePath, line: UInt = #line) {
        for path in grid.collectionView.indexPathsForVisibleItems() {
            guard let item = cell(grid, path.item) else { continue }
            XCTAssertEqual(
                item.view.toolTip, grid.photos[path.item].relativePath, "cellule \(path.item)", file: file, line: line
            )
        }
    }

    private func groupOf(_ ids: [Int64], primary: Int64) -> SelectionState {
        SelectionState(order: ids.filter { $0 != primary } + [primary], anchor: ids.first)
    }

    // MARK: Chemin « rien » : données identiques, décision et note changées

    func testUnchangedPhotosRepaintOnlyBadgeAndBandWithoutReconfiguringAnyCell() throws {
        let ids = (0..<40).map { 1000 + Int64($0) }
        let grid = try XCTUnwrap(mount(ids: ids))
        state.selection = groupOf([ids[1], ids[3]], primary: ids[3])
        pump()
        let before = try (0..<6).map { try XCTUnwrap(cell(grid, $0) as? PhotoItem) }
        let counts = before.map(\.configurationCount)

        state.decisions = [ids[2]: .keep]
        state.noteKeys = [ids[4]: 3]
        pump()

        for index in 0..<6 {
            let item = try XCTUnwrap(cell(grid, index) as? PhotoItem)
            XCTAssertTrue(item === before[index], "cellule \(index) conservée")
            XCTAssertEqual(item.configurationCount, counts[index], "aucune vignette rechargée (cellule \(index))")
        }
        XCTAssertNotNil((cell(grid, 2) as? PhotoItem)?.decisionIndicator)
        XCTAssertEqual((cell(grid, 4) as? PhotoItem)?.noteBand, .stars(3))
        XCTAssertEqual(collectionSelection(grid), [ids[1], ids[3]])
        XCTAssertEqual(grid.selectedID, ids[3])
    }

    // MARK: Chemin « cellules » : ajout en fin

    func testAppendedPhotosKeepExistingCellsSelectionAndPrimary() throws {
        let ids = (0..<40).map { 1000 + Int64($0) }
        let grid = try XCTUnwrap(mount(ids: ids))
        state.selection = groupOf([ids[0], ids[2], ids[5]], primary: ids[2])
        pump()
        let first = try XCTUnwrap(cell(grid, 0) as? PhotoItem)
        let configured = first.configurationCount

        state.photos = (ids + (0..<5).map { 2000 + Int64($0) }).map(photo)
        pump()

        XCTAssertEqual(grid.photos.count, 45)
        XCTAssertTrue(cell(grid, 0) === first, "la cellule gardée n'est pas recréée")
        XCTAssertEqual(first.configurationCount, configured, "la cellule gardée n'est pas reconfigurée")
        XCTAssertEqual(collectionSelection(grid), [ids[0], ids[2], ids[5]])
        XCTAssertEqual(grid.selectedID, ids[2])
        assertCellsShowTheirPhotos(grid)
    }

    // MARK: Chemin « rechargement » : ordre inversé

    func testReversedOrderReloadsAndRepositsTheWholeSelectionAndPrimary() throws {
        let ids = (0..<40).map { 1000 + Int64($0) }
        let grid = try XCTUnwrap(mount(ids: ids))
        state.selection = groupOf([ids[1], ids[4], ids[7]], primary: ids[4])
        pump()

        state.photos = ids.reversed().map(photo)
        pump()

        XCTAssertEqual(grid.photos.map(\.id), ids.reversed())
        XCTAssertEqual(collectionSelection(grid), [ids[1], ids[4], ids[7]], "le rechargement ne perd pas la sélection")
        XCTAssertEqual(grid.selectedID, ids[4])
        assertCellsShowTheirPhotos(grid)
    }

    // MARK: Mode liste + diff de données + ancre, en un seul passage

    func testListModeAndNewPhotosInOnePassKeepSelectionAndThePrimaryOnScreen() throws {
        let ids = (0..<400).map { 1000 + Int64($0) }
        let grid = try XCTUnwrap(mount(ids: ids))
        let primary = ids[200]
        state.selection = groupOf([ids[198], ids[199], primary], primary: primary)
        pump()
        let primaryFrame = try XCTUnwrap(frame(grid, 200))
        XCTAssertTrue(grid.collectionView.visibleRect.intersects(primaryFrame), "principale révélée avant le passage")

        state.displayMode = .list
        state.photos = (ids + (0..<10).map { 3000 + Int64($0) }).map(photo)
        pump()

        XCTAssertEqual(grid.photos.count, 410)
        XCTAssertTrue(cell(grid, 200) is PhotoListItem, "les cellules sont des lignes")
        XCTAssertEqual(collectionSelection(grid), [ids[198], ids[199], primary])
        XCTAssertEqual(grid.selectedID, primary)
        let listFrame = try XCTUnwrap(frame(grid, 200))
        XCTAssertTrue(grid.collectionView.visibleRect.intersects(listFrame), "la principale reste à l'écran en liste")
        assertCellsShowTheirPhotos(grid)
    }

    // MARK: Menu « Semblables » en liste après un changement de largeur

    func testSimilarMenuInListAfterWidthChangeTargetsTheClickedRow() throws {
        let ids = (0..<60).map { 1000 + Int64($0) }
        let grid = try XCTUnwrap(mount(ids: ids, width: 900, mode: .list))
        state.selection = .single(ids[0])
        pump()

        window.setContentSize(NSSize(width: 620, height: 640))
        pump()

        let rowFrame = try XCTUnwrap(frame(grid, 4))
        XCTAssertLessThan(rowFrame.width, 620, "la ligne suit la nouvelle largeur")
        let point = grid.collectionView.convert(NSPoint(x: rowFrame.midX, y: rowFrame.midY), to: nil)
        let event = try XCTUnwrap(NSEvent.mouseEvent(
            with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
        ))
        let menu = try XCTUnwrap(grid.collectionView.menu(for: event))
        let item = try XCTUnwrap(menu.items.first)
        XCTAssertEqual(item.title, "Find Similar Photos")
        XCTAssertTrue(NSApp.sendAction(item.action!, to: item.target, from: item))

        XCTAssertEqual(state.similarRequests, [ids[4]], "la cible est la ligne du clic droit")
        XCTAssertEqual(state.selection, .single(ids[0]), "le menu ne change pas la sélection")
    }
}
