import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Liste : une colonne, même demande de miniature, sélection, étoiles, décision et glissement.
@MainActor
final class LibraryListTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var state = SelectionState.empty

    override func setUp() async throws {
        _ = NSApplication.shared
        PhotoListItem.startedLoads = 0
        PhotoListItem.cancelledLoads = 0
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-list-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 280),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 280))
        grid.onSelectionGesture = { [unowned self] gesture in
            state = SelectionRules.apply(gesture, to: state, displayed: grid.photos.map(\.id))
            return state
        }
        grid.onSelectAll = { [unowned self] in
            state = SelectionRules.apply(.selectAll, to: state, displayed: grid.photos.map(\.id))
            return state
        }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    private func photos(_ count: Int, name: String? = nil) -> [Photo] {
        (0 ..< count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 7,
                relativePath: name ?? String(format: "lot/%04d.jpg", index),
                fileExtension: "jpg", byteSize: 20,
                modifiedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                state: .unavailable
            )
        }
    }

    private func show(_ photos: [Photo], mode: LibraryDisplayMode = .list, selection: SelectionState? = nil) {
        if let selection { state = selection }
        grid.apply(
            photos: photos, libraryID: 7, rootURL: nil, thumbnails: thumbnails,
            selectedID: state.primary, selection: state, focusToken: 0, decisions: [photos[0].id: .keep],
            noteKeys: [photos[0].id: 3], displayMode: mode
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    func testTheListUsesOneColumnAndTheSameThumbnailRequestAsTheGrid() {
        let sample = photos(1)[0]
        let gridCell = PhotoItem()
        _ = gridCell.view
        gridCell.configure(photo: sample, libraryID: 7, rootURL: nil, thumbnails: nil, noteKey: 3)
        let listCell = PhotoListItem()
        _ = listCell.view
        listCell.configure(photo: sample, libraryID: 7, rootURL: nil, thumbnails: nil, decision: .keep, noteKey: 3)
        XCTAssertEqual(listCell.thumbnailRequest, gridCell.thumbnailRequest)
        XCTAssertEqual(listCell.fileNameLineBreakMode, .byTruncatingTail)
        XCTAssertEqual(listCell.noteBand, .stars(3))
        XCTAssertEqual(listCell.decisionIndicator?.accessibilityLabel.isEmpty, false)
        let spoken = listCell.view.accessibilityLabel() ?? ""
        XCTAssertTrue(spoken.contains(sample.fileName))
        XCTAssertTrue(spoken.contains("3 étoiles"))
        XCTAssertTrue(spoken.contains("Décision"))

        listCell.view.frame = NSRect(x: 0, y: 0, width: 280, height: PhotoListItem.rowHeight)
        listCell.view.layoutSubtreeIfNeeded()
        let row = listCell.view as? ListRowView
        XCTAssertEqual(row?.tile.frame.height, 32)
        XCTAssertEqual(row?.band.frame.width, 72)
        XCTAssertLessThan(row?.tile.frame.height ?? 100, GridMetrics.itemSize(forWidth: 760).height)
        XCTAssertLessThan(row?.caption.frame.width ?? 0, 180, "le nom cède la place aux étoiles")
    }

    func testVisibleRowsAreTheOnlyOnesLoadedAndNavigationFollowsTheListOrder() {
        let items = photos(40)
        show(items, selection: .single(items[0].id))
        let visible = grid.collectionView.indexPathsForVisibleItems()
        XCTAssertFalse(visible.isEmpty)
        XCTAssertLessThan(visible.count, items.count)
        XCTAssertGreaterThan(PhotoListItem.startedLoads, 0)
        XCTAssertLessThan(PhotoListItem.startedLoads, items.count, "la liste ne charge pas chaque photo")
        let xs = visible.compactMap {
            grid.collectionView.collectionViewLayout?.layoutAttributesForItem(at: $0)?.frame.minX
        }
        XCTAssertEqual(Set(xs.map { Int($0) }).count, 1, "une seule colonne")

        window.makeFirstResponder(grid.collectionView)
        grid.collectionView.windowIsMainAndActive = { _ in true }
        press(124)
        XCTAssertEqual(state.primary, items[1].id, "flèche droite : la photo suivante de la liste")
        press(125)
        XCTAssertEqual(state.primary, items[2].id, "flèche bas : la même suivante, une colonne")
        press(126)
        XCTAssertEqual(state.primary, items[1].id)

        grid.collectionView.onSelectionGesture?(.shift(items[5].id))
        XCTAssertEqual(state.order.count, 5)
        XCTAssertEqual(state.order.first, items[1].id)
        XCTAssertEqual(state.order.last, items[5].id)

        pressSelectAll()
        XCTAssertEqual(state.ids.count, items.count)

        let dragged = grid.makeDragOffer(for: items[0].id)
        XCTAssertEqual(dragged?.photoIDs.first, items[0].id)
        XCTAssertEqual(dragged?.photoIDs.last, items[items.count - 1].id)
        XCTAssertEqual(dragged?.count, items.count, "le glissement emporte aussi les lignes hors écran")

        var decided: DecisionAction?
        grid.onDecision = { decided = $0 }
        grid.collectionView.windowIsMainAndActive = { _ in true }
        pressCharacter("p", keyCode: 35)
        XCTAssertEqual(decided, .keep)

        var rated = false
        grid.onRate = { _ in rated = true }
        let cell = grid.collectionView.item(at: IndexPath(item: 0, section: 0)) as? PhotoListItem
        cell?.onStarClick?(3)
        XCTAssertTrue(rated)

        let loadedBeforeScroll = PhotoListItem.startedLoads
        grid.collectionView.scrollToItems(
            at: [IndexPath(item: items.count - 1, section: 0)], scrollPosition: .bottom
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertLessThan(PhotoListItem.startedLoads, items.count)
        XCTAssertGreaterThanOrEqual(PhotoListItem.startedLoads, loadedBeforeScroll)

        let hanging = PhotoListItem()
        _ = hanging.view
        hanging.configure(photo: items[0], libraryID: 7, rootURL: nil, thumbnails: thumbnails, decision: nil, noteKey: 0)
        let cancelled = PhotoListItem.cancelledLoads
        hanging.startLoading()
        hanging.cancelLoading()
        XCTAssertGreaterThan(PhotoListItem.cancelledLoads, cancelled, "quitter l'écran annule la demande en cours")

        grid.apply(
            photos: [], libraryID: 7, rootURL: nil, thumbnails: thumbnails,
            selectedID: nil, selection: .empty, focusToken: 0, displayMode: .list
        )
        XCTAssertEqual(grid.collectionView.numberOfItems(inSection: 0), 0)

        let wide = photos(12)
        show(wide, mode: .thumbnails, selection: .single(wide[0].id))
        let columns = Set(grid.collectionView.indexPathsForVisibleItems().compactMap {
            grid.collectionView.collectionViewLayout?.layoutAttributesForItem(at: $0)?.frame.minX
        }.map { Int($0) })
        XCTAssertGreaterThan(columns.count, 1, "les vignettes gardent plusieurs colonnes")
    }

    private func press(_ code: UInt16) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: code
        )!
        window.firstResponder?.keyDown(with: event)
    }

    private func pressSelectAll() {
        window.makeFirstResponder(grid.collectionView)
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "a", charactersIgnoringModifiers: "a",
            isARepeat: false, keyCode: 0
        )!
        grid.collectionView.keyDown(with: event)
    }

    private func pressCharacter(_ text: String, keyCode: UInt16) {
        window.makeFirstResponder(grid.collectionView)
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text,
            isARepeat: false, keyCode: keyCode
        )!
        grid.collectionView.keyDown(with: event)
    }
}
