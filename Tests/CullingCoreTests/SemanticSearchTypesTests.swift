import XCTest
@testable import CullingCore

final class SemanticSearchTypesTests: XCTestCase {
    func testCoverageInvariantEligiblePlusIneligibleEqualsTotal() {
        let report = CoverageReport(
            entriesInView: 12,
            eligible: 5,
            shown: 5,
            ineligible: [
                .notIndexed: 4,
                .stale: 2,
                .unsupported: 1,
            ]
        )
        XCTAssertTrue(report.satisfiesInvariant)
        XCTAssertEqual(report.shown, 5)
    }

    func testCoverageInvariantFailsWhenCountsDoNotSum() {
        let report = CoverageReport(
            entriesInView: 10,
            eligible: 3,
            shown: 3,
            ineligible: [.pending: 4]
        )
        XCTAssertFalse(report.satisfiesInvariant)
    }

    func testSearchCutAndCorpusLimits() {
        XCTAssertEqual(SearchCut.limit, 200)
        XCTAssertEqual(SearchCorpusLimit.rows, 130_000)
    }

    func testShownCountCapsAtSearchCut() {
        XCTAssertEqual(CoverageReport.shownCount(eligible: 250), SearchCut.limit)
        XCTAssertEqual(CoverageReport.shownCount(eligible: 42), 42)
        XCTAssertEqual(CoverageReport.shownCount(eligible: 0), 0)
    }

    func testContentSearchStateEquality() {
        let query = ContentQuery(text: "chien", truncated: false, generation: 1)
        let coverage = CoverageReport(entriesInView: 1, eligible: 1, shown: 1)
        XCTAssertEqual(
            ContentSearchState.result(
                query: query, coverage: coverage, matchStrength: .clear,
                newlyAnalyzedSinceQuery: 0, showDespiteWeakMatch: false
            ),
            ContentSearchState.result(
                query: query, coverage: coverage, matchStrength: .clear,
                newlyAnalyzedSinceQuery: 0, showDespiteWeakMatch: false
            )
        )
        XCTAssertNotEqual(
            ContentSearchState.preparing,
            ContentSearchState.searching
        )
    }
}