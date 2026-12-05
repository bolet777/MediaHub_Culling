import CullingMedia
import XCTest

/// Photos emportées par un glissement. Aucune fenêtre, aucun catalogue.
final class PhotoDragRulesTests: XCTestCase {
    private let displayed = [Int64](1...6)

    func testASelectedPhotoCarriesTheWholeDisplayedSelectionInGridOrder() {
        let selection = SelectionState(order: [6, 2, 4], anchor: 6)
        let payload = PhotoDrag.payload(dragging: 2, libraryID: 7, selection: selection, displayed: displayed)
        XCTAssertEqual(payload, PhotoDrag.Payload(libraryID: 7, photoIDs: [2, 4, 6]))
        XCTAssertEqual(PhotoDrag.selectionAfterStart(dragging: 2, selection: selection, displayed: displayed), selection)
    }

    func testAnUnselectedPhotoCarriesOnlyItselfAndBecomesTheSelection() {
        let selection = SelectionState(order: [1, 3], anchor: 1)
        let payload = PhotoDrag.payload(dragging: 5, libraryID: 7, selection: selection, displayed: displayed)
        XCTAssertEqual(payload?.photoIDs, [5])
        XCTAssertEqual(
            PhotoDrag.selectionAfterStart(dragging: 5, selection: selection, displayed: displayed),
            .single(5)
        )
    }

    func testHiddenPhotosAreLeftOutEvenWhenTheyRemainSelected() {
        let selection = SelectionState(order: [1, 9, 3, 8], anchor: 1)
        let payload = PhotoDrag.payload(dragging: 3, libraryID: 7, selection: selection, displayed: displayed)
        XCTAssertEqual(payload?.photoIDs, [1, 3])
        XCTAssertFalse(payload?.photoIDs.contains(9) == true)
        XCTAssertFalse(payload?.photoIDs.contains(8) == true)
    }

    func testAPhotoOutsideTheResultCannotBeDragged() {
        let selection = SelectionState(order: [9], anchor: 9)
        XCTAssertNil(PhotoDrag.payload(dragging: 9, libraryID: 7, selection: selection, displayed: displayed))
        XCTAssertEqual(
            PhotoDrag.selectionAfterStart(dragging: 9, selection: selection, displayed: displayed),
            selection
        )
    }

    func testOffscreenDisplayedPhotosStayInThePayload() {
        let many = [Int64](1...40)
        let selection = SelectionState(order: many, anchor: 1)
        let payload = PhotoDrag.payload(dragging: 1, libraryID: 3, selection: selection, displayed: many)
        XCTAssertEqual(payload?.photoIDs, many)
        XCTAssertEqual(payload?.count, 40)
    }
}
