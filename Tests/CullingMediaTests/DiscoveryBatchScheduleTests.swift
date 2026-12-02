import CullingMedia
import XCTest

final class DiscoveryBatchScheduleTests: XCTestCase {
    func testSizesDoubleThenStayAtTheCeiling() {
        XCTAssertEqual(DiscoveryBatchSchedule.sizes(first: 20, maximum: 500, count: 9), [20, 40, 80, 160, 320, 500, 500, 500, 500])
    }

    func testCeilingBelowTheFirstBatchGivesConstantFirstBatches() {
        XCTAssertEqual(DiscoveryBatchSchedule.sizes(first: 20, maximum: 5, count: 4), [20, 20, 20, 20])
        XCTAssertEqual(DiscoveryBatchSchedule.sizes(first: 20, maximum: 20, count: 3), [20, 20, 20])
    }

    func testTwentyThousandPhotosNeedFortyFourBatches() {
        XCTAssertEqual(DiscoveryBatchSchedule.batchCount(total: 20_000, first: 20, maximum: 500), 44)
        XCTAssertEqual(DiscoveryBatchSchedule.batchCount(total: 0, first: 20, maximum: 500), 0)
        XCTAssertEqual(DiscoveryBatchSchedule.batchCount(total: 1, first: 20, maximum: 500), 1)
        XCTAssertEqual(DiscoveryBatchSchedule.batchCount(total: 20, first: 20, maximum: 500), 1)
        XCTAssertEqual(DiscoveryBatchSchedule.batchCount(total: 21, first: 20, maximum: 500), 2)
    }

    func testSizesAreNeverBelowTheFirstAndNeverDecrease() {
        for (first, maximum) in [(1, 1), (1, 7), (3, 100), (20, 500), (20, 19), (500, 500), (1, 1_000_000)] {
            let sizes = DiscoveryBatchSchedule.sizes(first: first, maximum: maximum, count: 40)
            XCTAssertEqual(sizes.first, first)
            XCTAssertTrue(sizes.allSatisfy { $0 >= first && $0 <= max(first, maximum) }, "\(first) \(maximum)")
            XCTAssertEqual(sizes, sizes.sorted(), "\(first) \(maximum)")
        }
    }

    func testNonPositiveInputsAreBoundedInsteadOfLooping() {
        XCTAssertEqual(DiscoveryBatchSchedule.size(at: 5, first: 0, maximum: 0), 1)
        XCTAssertEqual(DiscoveryBatchSchedule.batchCount(total: 3, first: -4, maximum: -4), 3)
    }
}
