import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Gestes remis à la vue. Aucune touche système.
@MainActor
final class SelectionGridTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var state = SelectionState.empty
    private var opened = 0
    private var list: [Photo] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory.appendingPathComponent("culling-selection-grid-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.collectionView.windowIsMainAndActive = { _ in true }
        list = photos(8)
        grid.onSelectionGesture = { [unowned self] gesture in
            state = SelectionRules.apply(gesture, to: state, displayed: list.map(\.id))
            return state
        }
        grid.onSelectAll = { [unowned self] in
            state = SelectionRules.apply(.selectAll, to: state, displayed: list.map(\.id))
            return state
        }
        grid.onReduceSelection = { [unowned self] in
            state = SelectionRules.apply(.collapse, to: state, displayed: list.map(\.id))
            return state
        }
        grid.onOpenViewer = { [unowned self] in opened += 1 }
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    func testClicksMatchTheRulesAndThePrimaryStaysDistinct() {
        show()
        click(0)
        click(3, modifiers: .command)
        click(5, modifiers: .command)
        XCTAssertEqual(state.order, [list[0].id, list[3].id, list[5].id])
        XCTAssertEqual(state.primary, list[5].id)
        XCTAssertEqual(grid.selectedID, list[5].id)
        XCTAssertEqual(grid.collectionView.selectionIndexPaths.count, 3)
        let primary = item(5)
        let other = item(3)
        let primaryPhoto = (primary?.view as? NoteCellView)?.tile
        let otherPhoto = (other?.view as? NoteCellView)?.tile
        XCTAssertEqual(primaryPhoto?.layer?.borderWidth, 3)
        XCTAssertEqual(otherPhoto?.layer?.borderWidth, 1)
        XCTAssertEqual(primaryPhoto?.accessibilityLabel(), "\(list[5].fileName), sélectionnée, photo principale")
        XCTAssertEqual(otherPhoto?.accessibilityLabel(), "\(list[3].fileName), sélectionnée")
        XCTAssertFalse(otherPhoto?.subviews.compactMap { $0 as? NSImageView }.filter { !$0.isHidden }.isEmpty ?? true)
        XCTAssertEqual((primary?.view as? NoteCellView)?.band.layer?.borderWidth ?? 0, 0)
        click(5, modifiers: .command)
        XCTAssertEqual(state.primary, list[3].id)
        XCTAssertEqual(state.anchor, list[3].id)
        XCTAssertFalse(state.ids.contains(list[5].id))
    }

    func testShiftReplacesTheRangeAndCommandShiftAddsIt() {
        show()
        click(1)
        click(4, modifiers: .shift)
        XCTAssertEqual(state.order, [list[1].id, list[2].id, list[3].id, list[4].id])
        XCTAssertEqual(state.anchor, list[1].id)
        XCTAssertEqual(state.primary, list[4].id)
        click(6, modifiers: [.command, .shift])
        XCTAssertEqual(state.primary, list[6].id)
        XCTAssertTrue(state.ids.isSuperset(of: [list[1].id, list[4].id, list[5].id, list[6].id]))
    }

    func testEmptyAreaClearsUnlessAModifierIsHeld() {
        show()
        click(2)
        clickEmpty()
        XCTAssertEqual(state, .empty)
        click(2)
        clickEmpty(modifiers: .command)
        XCTAssertEqual(state, .single(list[2].id))
    }

    func testSelectAllAndEscapeAndArrowsGoThroughTheModel() {
        show()
        click(2)
        grid.collectionView.selectAll(nil)
        XCTAssertEqual(state.primary, list[2].id)
        XCTAssertEqual(state.order.last, list[2].id)
        XCTAssertEqual(Set(state.order), Set(list.map(\.id)))
        press(keyCode: 53, characters: "\u{1b}")
        XCTAssertEqual(state, .single(list[2].id))
        press(keyCode: 124, characters: "")
        XCTAssertEqual(state, .single(list[3].id))
        press(keyCode: 123, characters: "", modifiers: .shift)
        XCTAssertEqual(state, .single(list[2].id))
    }

    func testSelectAllDoesNothingForATextFieldOrWithoutTheModelPath() throws {
        show()
        click(1)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 120, height: 22))
        field.isEditable = true
        field.isSelectable = true
        field.stringValue = "Camille"
        window.contentView?.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let before = state
        grid.collectionView.selectAll(nil)
        press(keyCode: 0, characters: "a", modifiers: .command, to: window.firstResponder)
        window.firstResponder?.perform(#selector(NSResponder.selectAll(_:)), with: nil)
        XCTAssertEqual(state, before)
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView, "le champ est le premier répondeur")
        XCTAssertEqual(editor.string, "Camille")
        XCTAssertEqual(editor.selectedRange().length, "Camille".count, "⌘A dans le champ sélectionne le texte")

        let paths = grid.collectionView.selectionIndexPaths
        grid.onSelectionGesture = nil
        grid.onSelectAll = nil
        grid.collectionView.selectAll(nil)
        XCTAssertEqual(grid.collectionView.selectionIndexPaths, paths)
        XCTAssertNotEqual(paths.count, list.count)
    }

    func testCommandAKeyEquivalentSelectsEveryDisplayedPhoto() {
        show()
        click(2)
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "a",
            charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0
        )!
        XCTAssertTrue(grid.collectionView.performKeyEquivalent(with: event))
        XCTAssertEqual(Set(state.order), Set(list.map(\.id)))
        XCTAssertEqual(state.primary, list[2].id)
        click(4)
        XCTAssertEqual(state, .single(list[4].id), "un clic après ⌘A remplace la sélection")
    }

    func testSelectAllIncludesPhotosOutsideTheVisibleArea() {
        list = photos(30)
        window.setContentSize(NSSize(width: 760, height: 220))
        grid.frame = NSRect(x: 0, y: 0, width: 760, height: 220)
        show()
        let visible = grid.collectionView.indexPathsForVisibleItems().count
        XCTAssertGreaterThan(visible, 0)
        XCTAssertLessThan(visible, list.count, "le résultat dépasse les cellules à l'écran")
        click(0)
        grid.collectionView.selectAll(nil)
        XCTAssertEqual(Set(state.order), Set(list.map(\.id)))
        XCTAssertEqual(state.primary, list[0].id)
        XCTAssertEqual(grid.collectionView.selectionIndexPaths.count, list.count)
    }

    func testDoubleClickOpensOnlyWithoutModifiers() {
        show()
        click(4)
        click(1, clicks: 2)
        XCTAssertEqual(opened, 1)
        XCTAssertEqual(state, .single(list[1].id))
        click(3, modifiers: .command, clicks: 2)
        click(2, modifiers: .shift, clicks: 2)
        XCTAssertEqual(opened, 1)
    }

    func testLegacySingleSelectionStillPublishesTheClickedPhoto() {
        grid.onSelectionGesture = nil
        var published: Int64?
        grid.onSelectionChange = { published = $0 }
        show()
        let path = IndexPath(item: 4, section: 0)
        grid.collectionView.selectionIndexPaths = [path]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [path])
        XCTAssertEqual(published, list[4].id)
        XCTAssertEqual(grid.selectedID, list[4].id)
    }

    func testTheCollectionViewDoesNotPublishItsOwnDragWriter() {
        // Le glissement vers une collection est une session à part. L'écrivain de la collection
        // reste vide : un clic ne lance pas un second glissement de vignettes.
        show()
        XCTAssertNil(grid.collectionView(grid.collectionView, pasteboardWriterForItemAt: IndexPath(item: 0, section: 0)))
    }

    func testMeasureTwentyThousandIndexPathsWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["CULLING_SELECTION_MEASURE"] == "1" else {
            throw XCTSkip("CULLING_SELECTION_MEASURE=1 pour M3. Rien n'est asserté.")
        }
        list = photos(20_000)
        let start = Date()
        let paths = Set((0..<list.count).map { IndexPath(item: $0, section: 0) })
        show()
        grid.collectionView.selectionIndexPaths = paths
        print("M3 \(paths.count) index en \(Date().timeIntervalSince(start)) s")
    }

    private func photos(_ count: Int) -> [Photo] {
        (0..<count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 1,
                relativePath: "p/IMG_\(String(format: "%04d", index)).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    private func show() {
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        grid.apply(
            photos: list, libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: state.primary, selection: state, focusToken: 1, decisions: [:]
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(window.makeFirstResponder(grid.collectionView))
    }

    private func item(_ index: Int) -> PhotoItem? {
        grid.collectionView.item(at: IndexPath(item: index, section: 0)) as? PhotoItem
    }

    private func click(_ index: Int, modifiers: NSEvent.ModifierFlags = [], clicks: Int = 1) {
        let path = IndexPath(item: index, section: 0)
        let frame = grid.collectionView.collectionViewLayout!.layoutAttributesForItem(at: path)!.frame
        let point = grid.collectionView.convert(CGPoint(x: frame.midX, y: frame.midY), to: nil)
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: index, clickCount: clicks, pressure: 1
        )!
        grid.collectionView.mouseDown(with: event)
    }

    private func clickEmpty(modifiers: NSEvent.ModifierFlags = []) {
        let local = NSPoint(x: 1, y: 1)
        XCTAssertNil(grid.collectionView.indexPathForItem(at: local))
        let point = grid.collectionView.convert(local, to: nil)
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 9, clickCount: 1, pressure: 1
        )!
        grid.collectionView.mouseDown(with: event)
    }

    private func press(
        keyCode: UInt16, characters: String, modifiers: NSEvent.ModifierFlags = [], to responder: NSResponder? = nil
    ) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
        )!
        (responder ?? grid.collectionView).keyDown(with: event)
    }
}
