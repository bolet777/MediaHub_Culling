import CullingCore
@testable import MediaHubCulling
import XCTest

final class ContentSearchDetailsFormattingTests: XCTestCase {
    func testDisplayedReasonsSumMatchesNotAnalyzedCount() {
        let coverage = CoverageReport(
            entriesInView: 7,
            eligible: 2,
            shown: 2,
            ineligible: [
                .notIndexed: 2,
                .stale: 1,
                .coupleMemberWithoutOwnVector: 1,
                .coveredByJPEG: 1,
            ]
        )
        XCTAssertTrue(coverage.satisfiesInvariant)
        let rows = ContentSearchDetailsFormatting.rows(coverage: coverage)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(ContentSearchDetailsFormatting.displayedIneligibleSum(coverage: coverage), 5)
        XCTAssertEqual(coverage.entriesInView - coverage.eligible, 5)
    }
}