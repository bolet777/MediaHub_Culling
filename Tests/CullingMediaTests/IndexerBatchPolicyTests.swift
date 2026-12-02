import CullingMedia
import XCTest

final class IndexerBatchPolicyTests: XCTestCase {
    private let policy = IndexerBatchPolicy(batchSize: 50, maximumWriteDelay: 0.25)

    func testNothingWaitingNeverWrites() {
        XCTAssertFalse(policy.shouldWrite(waiting: 0, elapsedSinceLastWrite: 10, readFinished: true))
    }

    func testAFullBatchWrites() {
        XCTAssertFalse(policy.shouldWrite(waiting: 49, elapsedSinceLastWrite: 0, readFinished: false))
        XCTAssertTrue(policy.shouldWrite(waiting: 50, elapsedSinceLastWrite: 0, readFinished: false))
    }

    func testTheDelayWrites() {
        XCTAssertFalse(policy.shouldWrite(waiting: 1, elapsedSinceLastWrite: 0.249, readFinished: false))
        XCTAssertTrue(policy.shouldWrite(waiting: 1, elapsedSinceLastWrite: 0.25, readFinished: false))
    }

    func testTheEndOfReadingWritesWhatIsLeft() {
        XCTAssertTrue(policy.shouldWrite(waiting: 1, elapsedSinceLastWrite: 0, readFinished: true))
    }

    func testStandardPolicyAndBounds() {
        XCTAssertEqual(IndexerBatchPolicy.standard.batchSize, 50)
        XCTAssertEqual(IndexerBatchPolicy.standard.maximumWriteDelay, 0.25)
        XCTAssertEqual(IndexerBatchPolicy(batchSize: 0, maximumWriteDelay: -1), IndexerBatchPolicy(batchSize: 1, maximumWriteDelay: 0))
    }
}
