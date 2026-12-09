import CullingCore
@testable import MediaHubCulling
import XCTest

final class ContentSearchInspectorLineTests: XCTestCase {
    func testGroupedCoupleShowsJPEGProvenanceDuringSearch() {
        let entry = BrowseEntry(identity: 1, kind: .couple, memberIDs: [1, 2])
        let line = ContentSearchInspectorLine.text(
            isContentSearchActive: true,
            browseEntries: [entry],
            selectedPhotoID: 1
        )
        XCTAssertEqual(line, ContentSearchText.inspectorJPEGProvenance)
    }

    func testSinglePhotoAndInactiveSearchShowNoLine() {
        let entry = BrowseEntry(identity: 3, kind: .single, memberIDs: [3])
        XCTAssertNil(
            ContentSearchInspectorLine.text(
                isContentSearchActive: false, browseEntries: [entry], selectedPhotoID: 3
            )
        )
        XCTAssertNil(
            ContentSearchInspectorLine.text(
                isContentSearchActive: true, browseEntries: [entry], selectedPhotoID: 3
            )
        )
    }
}