import CullingCore
import CullingMedia
import XCTest

final class ContentWeakMatchPolicyTests: XCTestCase {
    func testPlateauNegativeScoresMarkWeak() {
        let scores = [0.05, 0.04, 0.03]
        XCTAssertEqual(
            ContentWeakMatchPolicy.evaluate(scores: scores, eligibleInView: 50, entriesInView: 50),
            .weak
        )
    }

    func testClearPeakAboveThreshold() {
        let scores = [0.12, 0.08, 0.07]
        XCTAssertEqual(
            ContentWeakMatchPolicy.evaluate(scores: scores, eligibleInView: 50, entriesInView: 50),
            .clear
        )
    }

    func testBoundaryAtThresholdIsClear() {
        let threshold = ContentWeakMatchPolicy.absoluteBestScoreThreshold
        XCTAssertEqual(
            ContentWeakMatchPolicy.evaluate(scores: [threshold], eligibleInView: 3, entriesInView: 3),
            .clear
        )
        XCTAssertEqual(
            ContentWeakMatchPolicy.evaluate(
                scores: [threshold - 0.0001], eligibleInView: 3, entriesInView: 3
            ),
            .weak
        )
    }

    func testSmallEligibleCountUsesAbsoluteOnly() {
        let scores = [0.05]
        XCTAssertEqual(
            ContentWeakMatchPolicy.evaluate(scores: scores, eligibleInView: 4, entriesInView: 10),
            .weak
        )
    }

    func testEmptyScoresWeak() {
        XCTAssertEqual(
            ContentWeakMatchPolicy.evaluate(scores: [], eligibleInView: 0, entriesInView: 0),
            .weak
        )
    }

    func testCalibrationRevisionDocumented() {
        XCTAssertEqual(ContentWeakMatchPolicy.calibrationRevision, "046-provisoire-2026-12-11")
        XCTAssertEqual(ContentWeakMatchPolicy.absoluteBestScoreThreshold, 0.085, accuracy: 0.0001)
    }

    func testDisplayWindowShowMoreCapsAtEligible() {
        var window = ContentSearchDisplayWindow.initial(eligible: 150)
        XCTAssertFalse(window.canShowMore)
        window = ContentSearchDisplayWindow.initial(eligible: 450)
        XCTAssertTrue(window.canShowMore)
        window.showTwoHundredMore()
        XCTAssertEqual(window.visibleCount, 400)
        window.showTwoHundredMore()
        XCTAssertEqual(window.visibleCount, 450)
        XCTAssertFalse(window.canShowMore)
    }
}