import XCTest
@testable import CullingCore

final class KeywordWriteReconcileTests: XCTestCase {
    func testExternalAdditionIsKeptAndVerifiedRemovalIsNotRewritten() {
        let plan = KeywordWriteReconcile.plan(
            locals: [
                KeywordSyncInput(pathKey: "reportage", relation: .pending),
                KeywordSyncInput(pathKey: "ancien", relation: .verified),
            ],
            current: ["externe", "reportage"],
            agreed: ["ancien", "reportage"],
            written: ["ancien"]
        )
        XCTAssertTrue(plan.write.isEmpty)
        XCTAssertEqual(plan.alreadyPresent, ["reportage"])
        XCTAssertEqual(plan.conflicts, ["ancien"])
    }

    func testPreexistingRemovalIsNotReintroducedAndUnverifiedStaysWritable() {
        let plan = KeywordWriteReconcile.plan(
            locals: [
                KeywordSyncInput(pathKey: "lu", relation: .local),
                KeywordSyncInput(pathKey: "nouveau", relation: .pending),
            ],
            current: [],
            agreed: ["lu"],
            written: []
        )
        XCTAssertEqual(plan.leftRemoved, ["lu"])
        XCTAssertEqual(plan.write, ["nouveau"])
        XCTAssertTrue(plan.conflicts.isEmpty)
    }
}
