import CullingMedia
import XCTest

final class SemanticThroughputETATests: XCTestCase {
    func testETAAvailableAboveMinimumRate() async {
        let tracker = SemanticThroughputTracker()
        let t0 = Date(timeIntervalSinceReferenceDate: 1_000)
        for offset in stride(from: 0, to: 60, by: 10) {
            await tracker.recordValidCommit(at: t0.addingTimeInterval(Double(offset)))
        }
        let rate = await tracker.effectiveRate(reference: t0.addingTimeInterval(59))
        XCTAssertGreaterThanOrEqual(rate, SemanticThroughputTracker.minimumRateForETA)
        let eta = await tracker.estimatedRemainingSeconds(pending: 120, reference: t0.addingTimeInterval(59))
        XCTAssertNotNil(eta)
    }

    func testETAUnavailableBelowMinimumRate() async {
        let tracker = SemanticThroughputTracker()
        let t0 = Date(timeIntervalSinceReferenceDate: 2_000)
        await tracker.recordValidCommit(at: t0)
        let eta = await tracker.estimatedRemainingSeconds(pending: 50, reference: t0.addingTimeInterval(30))
        XCTAssertNil(eta)
    }

    func testSixtySecondWindow() async {
        let tracker = SemanticThroughputTracker()
        let t0 = Date(timeIntervalSinceReferenceDate: 3_000)
        await tracker.recordValidCommit(at: t0.addingTimeInterval(-120))
        await tracker.recordValidCommit(at: t0)
        let rate = await tracker.effectiveRate(reference: t0)
        XCTAssertEqual(rate, 1.0 / SemanticThroughputTracker.windowSeconds, accuracy: 0.0001)
    }
}