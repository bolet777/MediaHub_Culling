import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class SemanticAutoStartTests: XCTestCase {
    override func tearDown() async throws {
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        await BackgroundWorkAdmission.shared.testing_reset()
    }

    func testAutoStartAfterDelayWhenConditionsOK() async throws {
        let host = try makeHost(autoAnalyze: true)
        defer { host.close() }
        try await host.open(photoCount: 2)
        try host.assertLibraryReadyForSemanticIndexing(expectedPhotoCount: 2)
        XCTAssertTrue(try SemanticIndexingPendingWork.hasPendingEncoding(
            catalog: XCTUnwrap(host.model.catalog),
            library: XCTUnwrap(try host.model.catalog?.library(id: XCTUnwrap(host.model.selectedLibraryID))),
            vectorSpace: .testMockV1
        ))
        host.model.semanticSession.testingAutoStartDidFire = false
        host.model.semanticSession.testingStartCount = 0
        host.model.semanticSession.testingAutoStartDelay = 0
        host.model.semanticAutoStartNoteModelReadinessChanged()
        try await host.waitUntil(timeout: 3) { host.model.semanticSession.testingAutoStartDidFire }
        XCTAssertGreaterThanOrEqual(host.model.semanticSession.testingStartCount, 1)
    }

    func testAutoStartFakeClockWaitsUntilAdvance() async throws {
        let host = try makeHost(autoAnalyze: true)
        defer { host.close() }
        try await host.open(photoCount: 2)
        host.model.semanticSession.testingAutoStartDidFire = false
        host.model.semanticSession.testingAutoStartDelay = 2
        host.model.cancelSemanticAutoStartSchedule()
        host.model.scheduleSemanticAutoStartIfNeeded()
        try await host.waitUntil(timeout: 1) { host.model.semanticSession.autoStartScheduleToken != nil }
        await Task.yield()
        XCTAssertFalse(host.model.semanticSession.testingAutoStartDidFire)
        host.clock.advance(by: 2)
        try await host.waitUntil(timeout: 2) { host.model.semanticSession.testingAutoStartDidFire }
    }

    func testNoAutoStartWhileDiscoveryAdmissionActive() async throws {
        let host = try makeHost(autoAnalyze: true)
        defer { host.close() }
        try await host.open(photoCount: 2)
        await BackgroundWorkAdmission.shared.discoveryBegan()
        host.model.semanticSession.testingAutoStartDelay = 1
        host.model.scheduleSemanticAutoStartIfNeeded()
        host.clock.advance(by: 1.2)
        try await host.waitUntil(timeout: 1) {
            host.model.semanticIndexingStatus.phase == .idle && host.model.semanticSession.runToken == nil
        }
        XCTAssertEqual(host.model.semanticIndexingStatus.phase, .idle)
        XCTAssertNil(host.model.semanticSession.runToken)
        await BackgroundWorkAdmission.shared.discoveryEnded()
    }

    func testNoAutoStartWhenUserPaused() async throws {
        var policy = SemanticAnalysisPolicy.default
        policy.userPaused = true
        let host = try makeHost(autoAnalyze: true, policy: policy)
        defer { host.close() }
        try await host.open(photoCount: 2)
        host.model.semanticSession.testingAutoStartDelay = 1
        host.model.scheduleSemanticAutoStartIfNeeded()
        host.clock.advance(by: 2)
        try await host.waitUntil(timeout: 1) { host.model.semanticSession.autoStartTask == nil || host.model.semanticSession.autoStartScheduleToken == nil }
        XCTAssertNil(host.model.semanticSession.runToken)
    }

    func testNoAutoStartWhenSettingDisabled() async throws {
        let host = try makeHost(autoAnalyze: false)
        defer { host.close() }
        try await host.open(photoCount: 2)
        host.model.semanticSession.testingAutoStartDelay = 1
        host.model.scheduleSemanticAutoStartIfNeeded()
        host.clock.advance(by: 2)
        try await host.waitUntil(timeout: 1) { host.model.semanticSession.autoStartTask == nil || host.model.semanticSession.autoStartScheduleToken == nil }
        XCTAssertNil(host.model.semanticSession.runToken)
    }

    private func makeHost(autoAnalyze: Bool, policy: SemanticAnalysisPolicy? = nil) throws -> AutoStartTestHost {
        var loaded = policy ?? SemanticAnalysisPolicy.default
        loaded.autoAnalyzeEnabled = autoAnalyze
        let suite = "semantic-autostart-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        SemanticAnalysisPolicyStorage.save(loaded, to: defaults)
        return try AutoStartTestHost(preferences: defaults, clock: FakeAutoStartClock())
    }
}

@MainActor
private final class AutoStartTestHost {
    let support: URL
    let library: TemporaryLibrary
    let clock: FakeAutoStartClock
    private let preferences: UserDefaults
    private(set) var model: AppModel!

    init(preferences: UserDefaults, clock: FakeAutoStartClock) throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-autostart-\(UUID().uuidString)")
        library = try TemporaryLibrary(prefix: "semantic-autostart-lib")
        self.preferences = preferences
        self.clock = clock
    }

    func open(photoCount: Int) async throws {
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            chooseNotesActivation: { _ in true },
            chooseDecisionsActivation: { _ in true },
            chooseKeywordsActivation: { _ in true }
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

    func assertLibraryReadyForSemanticIndexing(expectedPhotoCount: Int) throws {
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let catalog = try XCTUnwrap(model.catalog)
        XCTAssertEqual(try catalog.photos(inLibrary: libraryID).count, expectedPhotoCount)
    }

    func waitUntilAutoStartEffect(timeout: TimeInterval) async throws {
        try await waitUntil(timeout: timeout) {
            if self.model.semanticSession.runToken != nil { return true }
            if case .running = self.model.semanticIndexingStatus.phase { return true }
            return ((try? self.indexedPhotoCount()) ?? 0) >= 2
        }
    }

    func indexedPhotoCount() throws -> Int {
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let photos = try catalog.photos(inLibrary: libraryID)
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: .testMockV1)
        defer { try? index.shutDown() }
        let library = try XCTUnwrap(try catalog.library(id: libraryID))
        let space = SemanticVectorSpace.testMockV1
        let ctx = SemanticEmbeddingServeContext(activeVectorSpaceID: space.id, visibleLibraryIDs: [library.id])
        return photos.filter {
            (try? index.servedEmbedding(assetID: $0.id, context: ctx, photoInCatalog: $0)) != nil
        }.count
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