import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticAnalysisTestDoublesTests: XCTestCase {
  func testFakeThermalAndPowerProviders() {
    let thermal = FakeThermalStateProvider(thermalState: .fair)
    XCTAssertEqual(thermal.thermalState, .fair)
    thermal.setThermalState(.serious)
    XCTAssertEqual(thermal.thermalState, .serious)

    let power = FakePowerStateProvider(isOnACPower: false, batteryLevelPercent: 42)
    XCTAssertFalse(power.isOnACPower)
    XCTAssertEqual(power.batteryLevelPercent, 42)
  }

  func testFakeAutoStartClockAdvances() async throws {
    let clock = FakeAutoStartClock()
    let start = clock.now()
    let target = start.addingTimeInterval(45)
    let sleepTask = Task {
      try await clock.sleep(until: target)
    }
    await Task.yield()
    clock.advance(by: 10)
    XCTAssertFalse(sleepTask.isCancelled)
    clock.advance(by: 40)
    try await sleepTask.value
    let after = clock.now()
    XCTAssertEqual(after.timeIntervalSince(start), 50, accuracy: 0.001)
  }
}