import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class SemanticBackgroundRobustnessTests: XCTestCase {
  override func tearDown() {
    let semaphore = DispatchSemaphore(value: 0)
    Task {
      await SemanticIndexingCooperativePause.shared.testing_reset()
      await SemanticHeavyEncodingLimiter.shared.testing_reset()
      semaphore.signal()
    }
    _ = semaphore.wait(timeout: .now() + 2)
  }

  func testLibraryChangeCancelsIndexingAndClearsRun() async throws {
    let barrier = SignallingBarrierSemanticImageEncoder()
    let entered = EncodeInvocationTracker()
    barrier.onEncodeEntered { entered.recordEncode() }
    let host = try RobustnessHost(encoder: { _ in barrier })
    defer {
      barrier.releaseBarrier()
      host.close()
    }
    try await host.open(photoCount: 4)
    host.model.startSemanticIndexing()
    try await host.waitUntil { entered.encodeCallCount >= 1 }
    try await host.addSecondLibrary(photoCount: 1)
    XCTAssertNil(host.model.semanticRunToken)
    XCTAssertEqual(host.model.semanticIndexingStatus.phase, .idle)
    barrier.releaseBarrier()
  }

  func testRecoveryClearsInProgressWithoutTouchingValid() async throws {
    let host = try RobustnessHost()
    defer { host.close() }
    try await host.open(photoCount: 2)
    let catalog = try XCTUnwrap(host.model.catalog)
    let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
    let photos = try catalog.photos(inLibrary: libraryID)
    let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: .testMockV1)
    try index.storeValid(
      photo: photos[0],
      vectorSpaceID: SemanticVectorSpace.testMockV1.id,
      vector: try SemanticTestSupport.mockValidVector(space: .testMockV1, seed: 1)
    )
    try index.markInProgress(assetID: photos[1].id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)
    _ = try SemanticIndexingRecovery.recoverAbandonedInProgress(
      index: index,
      vectorSpaceID: SemanticVectorSpace.testMockV1.id
    )
    let validAfter = try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)
    XCTAssertEqual(validAfter?.state, .valid)
    let pending = try index.storedEmbedding(assetID: photos[1].id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)
    XCTAssertNotEqual(pending?.state, .inProgress)
    try? index.shutDown()
  }

}

@MainActor
private final class RobustnessHost {
  let support: URL
  let library: TemporaryLibrary
  let preferencesName: String
  private let encoderFactory: @Sendable (Catalog) throws -> any SemanticImageEncoding
  private(set) var model: AppModel!

  init(
    encoder: @escaping @Sendable (Catalog) throws -> any SemanticImageEncoding = { _ in DeterministicSemanticImageEncoder() }
  ) throws {
    support = FileManager.default.temporaryDirectory
      .appendingPathComponent("semantic-robust-\(UUID().uuidString)")
    preferencesName = "semantic-robust-\(UUID().uuidString)"
    library = try TemporaryLibrary(prefix: "semantic-robust-lib")
    encoderFactory = encoder
  }

  func open(photoCount: Int) async throws {
    model = AppModel(
      catalogDirectory: support.appendingPathComponent("catalog"),
      cacheDirectory: support.appendingPathComponent("cache"),
      folders: OpenFolderAccess(),
      preferences: UserDefaults(suiteName: preferencesName)!,
      keywordIndexer: { _ in IdleKeywordIndexer() },
      semanticServices: .testMock(encoder: encoderFactory),
      chooseFolder: { nil },
      chooseWriteFolder: { nil }
    )
    model.semanticSystemConditionMonitoring = SystemConditionMonitoring(
      thermal: FakeThermalStateProvider(thermalState: .nominal),
      power: FakePowerStateProvider()
    )
    model.testingSemanticAutoStartClock = FakeAutoStartClock()
    await model.start()?.value
    if model.photos.isEmpty {
      for index in 0..<photoCount {
        try library.addImage("R_\(index).jpg", format: .jpeg, shade: Double(index) / 9)
      }
      await model.add(folder: library.root)
      try await waitUntil { self.model.photos.count == photoCount && self.model.activeRun == nil }
    }
    ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
  }

  func addSecondLibrary(photoCount: Int) async throws {
    let other = try TemporaryLibrary(prefix: "semantic-robust-other")
    defer { other.remove() }
    for index in 0..<photoCount {
      try other.addImage("O_\(index).jpg", format: .jpeg, shade: Double(index) / 8)
    }
    await model.add(folder: other.root)
    try await waitUntil { self.model.photos.count == photoCount && self.model.activeRun == nil }
  }

  func waitUntil(timeout: TimeInterval = 12, _ condition: @MainActor () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      try await Task.sleep(nanoseconds: 20_000_000)
    }
    XCTAssertTrue(condition(), "waitUntil timeout")
  }

  func close() {
    model?.shutDown()
    library.remove()
    try? FileManager.default.removeItem(at: support)
    if let suite = UserDefaults(suiteName: preferencesName) {
      UserDefaults().removePersistentDomain(forName: preferencesName)
      _ = suite
    }
  }
}