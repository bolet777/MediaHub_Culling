import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticWorkerCapPolicyTests: XCTestCase {
    func testNominalOnACUsesProductionCap() {
        let power = FakePowerStateProvider(isOnACPower: true)
        let decision = SemanticWorkerCapPolicy.evaluate(
            thermalState: .nominal,
            power: power,
            skipAnalysisOnBattery: false
        )
        XCTAssertEqual(decision.maxWorkers, SemanticEncodingConcurrency.productionWorkerCount())
        XCTAssertFalse(decision.shouldPause)
    }

    func testFairThermalCapsAtTwo() {
        let power = FakePowerStateProvider(isOnACPower: true)
        let decision = SemanticWorkerCapPolicy.evaluate(thermalState: .fair, power: power, skipAnalysisOnBattery: false)
        XCTAssertEqual(decision.maxWorkers, 2)
        XCTAssertEqual(decision.throttleReason, .thermalFair)
    }

    func testCriticalPauses() {
        let power = FakePowerStateProvider(isOnACPower: true)
        let decision = SemanticWorkerCapPolicy.evaluate(
            thermalState: .critical,
            power: power,
            skipAnalysisOnBattery: false
        )
        XCTAssertEqual(decision.maxWorkers, 0)
        XCTAssertTrue(decision.shouldPause)
    }

    func testBatteryLowPauses() {
        let power = FakePowerStateProvider(isOnACPower: false, batteryLevelPercent: 15)
        let decision = SemanticWorkerCapPolicy.evaluate(
            thermalState: .nominal,
            power: power,
            skipAnalysisOnBattery: false
        )
        XCTAssertTrue(decision.shouldPause)
        XCTAssertEqual(decision.throttleReason, .batteryLow)
    }

    func testBatteryPolicyWhenSkipEnabled() {
        let power = FakePowerStateProvider(isOnACPower: false, batteryLevelPercent: 80)
        let decision = SemanticWorkerCapPolicy.evaluate(
            thermalState: .nominal,
            power: power,
            skipAnalysisOnBattery: true
        )
        XCTAssertTrue(decision.shouldPause)
        XCTAssertEqual(decision.throttleReason, .batteryPolicy)
    }

    func testBatteryOtherwiseOneWorker() {
        let power = FakePowerStateProvider(isOnACPower: false, batteryLevelPercent: 80)
        let decision = SemanticWorkerCapPolicy.evaluate(
            thermalState: .nominal,
            power: power,
            skipAnalysisOnBattery: false
        )
        XCTAssertEqual(decision.maxWorkers, 1)
    }
}