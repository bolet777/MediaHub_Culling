import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class SemanticPauseResumeTests: XCTestCase {
    override func tearDown() async throws {
        await SemanticIndexingCooperativePause.shared.testing_reset()
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
    }

    func testNoAutoStartWhenUserPaused() async throws {
        var policy = SemanticAnalysisPolicy.default
        policy.userPaused = true
        let host = try PauseTestHost(policy: policy)
        defer { host.close() }
        try await host.open(photoCount: 2)
        host.model.semanticSession.testingAutoStartDelay = 0.5
        host.model.scheduleSemanticAutoStartIfNeeded()
        host.clock.advance(by: 1)
        try await host.waitUntil(timeout: 1) { host.model.semanticSession.autoStartTask == nil || host.model.semanticSession.autoStartScheduleToken == nil }
        XCTAssertNil(host.model.semanticSession.runToken)
    }

    func testUserPausePersistedAcrossReload() throws {
        let suite = "semantic-pause-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var policy = SemanticAnalysisPolicy.default
        policy.userPaused = true
        policy.userPausedAt = Date(timeIntervalSinceReferenceDate: 99_000)
        SemanticAnalysisPolicyStorage.save(policy, to: defaults)
        let loaded = SemanticAnalysisPolicyStorage.load(from: defaults)
        XCTAssertTrue(loaded.userPaused)
        XCTAssertEqual(loaded.userPausedAt, policy.userPausedAt)
    }

    func testPauseShowsDistinctStateFromNotStarted() async throws {
        let host = try PauseTestHost()
        defer { host.close() }
        try await host.open(photoCount: 4)
        try await activateContentSearch(on: host.model)
        host.model.pauseSemanticAnalysis()
        XCTAssertTrue(host.model.loadSemanticAnalysisPolicy().userPaused)
        XCTAssertEqual(host.model.contentSearchAnalysisStatusText, ContentSearchText.Analysis.paused)
        XCTAssertNotEqual(
            host.model.contentSearchAnalysisStatusText,
            ContentSearchText.Analysis.notStarted(count: 4)
        )
    }

    func testCooperativePauseDoesNotLeaveInProgress() async throws {
        let host = try PauseTestHost()
        defer { host.close() }
        try await host.open(photoCount: 200)
        host.model.startSemanticIndexing()
        try await host.waitUntil(timeout: 15) {
            if host.model.semanticSession.runToken != nil { return true }
            switch host.model.semanticIndexingStatus.phase {
            case .running, .encoding: return true
            case .idle: return false
            }
        }
        guard host.model.semanticSession.runToken != nil else {
            XCTFail("l'indexation s'est terminée avant la pause")
            return
        }
        host.model.pauseSemanticAnalysis()
        XCTAssertTrue(host.model.loadSemanticAnalysisPolicy().userPaused)
        try await host.waitUntil(timeout: 12) {
            host.model.semanticIndexingStatus.phase == .idle
        }
        let catalog = try XCTUnwrap(host.model.catalog)
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let photos = try catalog.photos(inLibrary: libraryID)
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: .testMockV1)
        defer { try? index.shutDown() }
        for photo in photos {
            let raw = try index.storedEmbedding(assetID: photo.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)
            XCTAssertNotEqual(raw?.state, .inProgress, "inProgress interrompu doit redevenir pending")
        }
    }

    func testSystemPauseMessageLowBattery() async throws {
        let thermal = FakeThermalStateProvider(thermalState: .nominal)
        let power = FakePowerStateProvider(isOnACPower: false, batteryLevelPercent: 12, isLowPowerModeEnabled: false)
        let host = try PauseTestHost(policy: SemanticAnalysisPolicy.default)
        defer { host.close() }
        try await host.open(photoCount: 2)
        try await activateContentSearch(on: host.model)
        host.model.semanticSession.systemConditionMonitoring = SystemConditionMonitoring(thermal: thermal, power: power)
        host.model.tickSemanticSystemConditions()
        XCTAssertEqual(host.model.semanticSession.systemPauseReason, .batteryLow)
        XCTAssertEqual(
          host.model.contentSearchAnalysisStatusText,
          ContentSearchText.Analysis.systemPaused(reason: .batteryLow, done: nil, total: nil)
        )
    }

    func testThrottledMessageWhileFairThermal() async throws {
        let thermal = FakeThermalStateProvider(thermalState: .fair)
        let host = try PauseTestHost()
        defer { host.close() }
        try await host.open(photoCount: 4)
        host.model.semanticSession.systemConditionMonitoring = SystemConditionMonitoring(thermal: thermal, power: FakePowerStateProvider())
        host.model.tickSemanticSystemConditions()
        XCTAssertEqual(host.model.semanticSession.systemThrottleReason, .thermalFair)
        try await activateContentSearch(on: host.model)
        host.model.applySemanticIndexingStatus(SemanticIndexingStatus(phase: .running(completed: 2, total: 40)))
        host.model.semanticSession.systemThrottleReason = .thermalFair
        XCTAssertEqual(
          host.model.contentSearchAnalysisStatusText,
          ContentSearchText.Analysis.throttledWithReason(reason: .thermalFair, done: 2, total: 40)
        )
    }

    private func activateContentSearch(on model: AppModel) async throws {
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText("pause-test")
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
    }
}

@MainActor
private final class PauseTestHost {
    let support: URL
    let library: TemporaryLibrary
    let clock: FakeAutoStartClock
    private let preferences: UserDefaults
    private(set) var model: AppModel!

    init(
        policy: SemanticAnalysisPolicy = .default,
        encoder: @escaping @Sendable (Catalog) throws -> any SemanticImageEncoding = { _ in DeterministicSemanticImageEncoder() }
    ) throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-pause-\(UUID().uuidString)")
        library = try TemporaryLibrary(prefix: "semantic-pause-lib")
        let suite = "semantic-pause-prefs-\(UUID().uuidString)"
        preferences = UserDefaults(suiteName: suite)!
        SemanticAnalysisPolicyStorage.save(policy, to: preferences)
        clock = FakeAutoStartClock()
        self.encoder = encoder
    }

    private let encoder: @Sendable (Catalog) throws -> any SemanticImageEncoding

    func open(photoCount: Int) async throws {
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: encoder),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            chooseNotesActivation: { _ in true },
            chooseDecisionsActivation: { _ in true },
            chooseKeywordsActivation: { _ in true }
        )
        model.semanticSession.systemConditionMonitoring = SystemConditionMonitoring(
            thermal: FakeThermalStateProvider(thermalState: .nominal),
            power: FakePowerStateProvider()
        )
        model.semanticSession.testingClock = clock
        await model.start()?.value
        for index in 0..<photoCount {
            try library.addImage("IMG_\(index).jpg", format: .jpeg, shade: Double(index) / 10)
        }
        await model.add(folder: library.root)
        try await waitUntil { self.model.photos.count == photoCount && self.model.activeRun == nil }
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
    }

    func waitUntil(timeout: TimeInterval = 8, _ condition: @MainActor () -> Bool) async throws {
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
    }
}