import CullingMedia
import XCTest

final class SemanticIndexerWorkerCapTests: XCTestCase {
    func testGateImmediateDecrease() async {
        let gate = SemanticIndexingWorkerCapGate(initialAllowed: 4)
        await gate.applyTarget(1)
        let allowed = await gate.allowedWorkerCount()
        XCTAssertEqual(allowed, 1)
    }

    func testGateProgressiveIncrease() async throws {
        let gate = SemanticIndexingWorkerCapGate(initialAllowed: 1)
        await gate.applyTarget(3)
        try await Task.sleep(nanoseconds: 50_000_000)
        let midway = await gate.allowedWorkerCount()
        XCTAssertGreaterThanOrEqual(midway, 1)
        try await Task.sleep(nanoseconds: 1_200_000_000)
        let final = await gate.allowedWorkerCount()
        XCTAssertEqual(final, 3)
    }

}