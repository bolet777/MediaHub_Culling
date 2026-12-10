import CullingMedia
import XCTest

final class SemanticAnalysisPolicyTests: XCTestCase {
  private var defaults: UserDefaults!
  private var suiteName: String!

  override func setUp() {
    suiteName = "semantic-policy-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
    defaults = nil
    suiteName = nil
  }

  func testDefaultLoadWhenKeysAbsent() {
    let loaded = SemanticAnalysisPolicyStorage.load(from: defaults)
    XCTAssertEqual(loaded, SemanticAnalysisPolicy.default)
  }

  func testRoundTripPersistence() {
    var policy = SemanticAnalysisPolicy.default
    policy.autoAnalyzeEnabled = false
    policy.skipAnalysisOnBattery = true
    policy.userPaused = true
    policy.userPausedAt = Date(timeIntervalSinceReferenceDate: 123_456)
    SemanticAnalysisPolicyStorage.save(policy, to: defaults)

    let loaded = SemanticAnalysisPolicyStorage.load(from: defaults)
    XCTAssertFalse(loaded.autoAnalyzeEnabled)
    XCTAssertTrue(loaded.skipAnalysisOnBattery)
    XCTAssertTrue(loaded.userPaused)
    XCTAssertEqual(loaded.userPausedAt, policy.userPausedAt)
    XCTAssertNil(loaded.lastSystemThrottleReason)
  }
}