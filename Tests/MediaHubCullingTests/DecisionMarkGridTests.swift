import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
final class DecisionMarkGridTests: XCTestCase {
    private func makePhoto(id: Int64, name: String) -> Photo {
        Photo(
            id: id, libraryId: 1, relativePath: name, fileExtension: "jpg", byteSize: 12,
            modifiedAt: .distantPast, state: .present
        )
    }

    func testGridAndListShareSymbolsAndAccessibilityLabels() {
        let photo = makePhoto(id: 1, name: "a.jpg")
        let grid = PhotoItem()
        _ = grid.view
        let list = PhotoListItem()
        _ = list.view

        for decision in [PhotoDecision.keep, .maybe, .reject] {
            grid.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: decision)
            list.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: decision, noteKey: 0)
            XCTAssertEqual(grid.decisionIndicator?.symbol, decision.action.symbol)
            XCTAssertEqual(list.decisionIndicator?.symbol, decision.action.symbol)
            XCTAssertEqual(
                grid.decisionIndicator?.accessibilityLabel,
                DecisionMarkStyle.decisionText(decision)
            )
            XCTAssertEqual(list.decisionIndicator?.accessibilityLabel, grid.decisionIndicator?.accessibilityLabel)
        }

        grid.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: nil)
        list.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: nil, noteKey: 0)
        XCTAssertNil(grid.decisionIndicator)
        XCTAssertNil(list.decisionIndicator)

        XCTAssertEqual(DecisionAction.reject.symbol, "xmark")
        XCTAssertNotEqual(DecisionAction.reject.symbol, "trash")
        grid.view.frame = NSRect(x: 0, y: 0, width: 160, height: 200)
        grid.view.layoutSubtreeIfNeeded()
        grid.configure(photo: photo, libraryID: 1, rootURL: nil, thumbnails: nil, decision: .keep)
        XCTAssertNotNil(grid.decisionBadgeFrameInCell())
        XCTAssertFalse(
            grid.decisionBadgeFrameInCell()!.intersects(grid.imageFrame),
            "la petite icône reste hors de la photo"
        )
    }
}