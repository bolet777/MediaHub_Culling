import CullingCore
import CullingMedia
import XCTest

final class GroupDecisionSummaryTests: XCTestCase {
    func testAUniformGroupReportsThatSingleState() {
        let summary = GroupDecisionSummary.make(ids: [1, 2, 3], decisions: [1: .reject, 2: .reject, 3: .reject])
        XCTAssertTrue(summary.isUniform)
        XCTAssertEqual(summary.uniformDecision, .some(.reject))
        XCTAssertEqual(summary.total, 3)
        XCTAssertEqual(summary.counts, [.some(.reject): 3])
    }

    func testAMixedGroupKeepsOnlyTheNonZeroCountsAndNoUniformDecision() {
        let summary = GroupDecisionSummary.make(
            ids: [1, 2, 3, 4, 5],
            decisions: [1: .keep, 2: .keep, 3: .maybe, 4: .maybe, 5: .reject]
        )
        XCTAssertFalse(summary.isUniform)
        XCTAssertTrue(summary.uniformDecision == nil)
        XCTAssertEqual(summary.kept, 2)
        XCTAssertEqual(summary.maybe, 2)
        XCTAssertEqual(summary.rejected, 1)
        XCTAssertEqual(summary.undecided, 0)
        XCTAssertNil(summary.counts[.none])
    }

    func testAPhotoMissingFromTheDictionaryCountsAsUndecided() {
        let summary = GroupDecisionSummary.make(ids: [1, 2, 2], decisions: [:])
        XCTAssertTrue(summary.isUniform)
        XCTAssertEqual(summary.uniformDecision, .some(.none))
        XCTAssertEqual(summary.undecided, 2, "le doublon ne compte qu'une fois")
        XCTAssertEqual(summary.total, 2)
    }

    func testAnEmptyTargetIsNotUniform() {
        let summary = GroupDecisionSummary.make(ids: [], decisions: [1: .keep])
        XCTAssertFalse(summary.isUniform)
        XCTAssertEqual(summary.total, 0)
        XCTAssertTrue(summary.counts.isEmpty)
    }
}
