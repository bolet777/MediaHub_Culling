import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchAnalysisTests: XCTestCase {
    override func tearDown() {
        let semaphore = DispatchSemaphore(value: 0)
        Task {
            await BackgroundWorkAdmission.shared.testing_reset()
            await SemanticHeavyEncodingLimiter.shared.testing_reset()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 2)
    }

    private func makeHost(
        photoCount: Int,
        attachContentSearch: Bool = true,
        encoder: @escaping @Sendable (Catalog) throws -> any SemanticImageEncoding = { _ in
            DeterministicSemanticImageEncoder()
        }
    ) async throws -> (AppModel, TemporaryLibrary, URL, EncodeInvocationTracker) {
        let tracker = EncodeInvocationTracker()
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("cs-analysis-\(UUID().uuidString)")
        let library = try TemporaryLibrary(prefix: "cs-analysis-lib")
        let preferences = UserDefaults(suiteName: "cs-analysis-\(UUID().uuidString)")!
        let services: SemanticIndexingServices = .testMock(encoder: { catalog in
            try encoder(catalog)
        })
        let         model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: services,
            chooseFolder: { nil },
            chooseWriteFolder: { nil }
        )
        model.semanticSystemConditionMonitoring = SystemConditionMonitoring(
            thermal: FakeThermalStateProvider(thermalState: .nominal),
            power: FakePowerStateProvider()
        )
        model.testingSemanticAutoStartClock = FakeAutoStartClock()
        await model.start()?.value
        for index in 0..<photoCount {
            try library.addImage("2024/01/p-\(index).jpg", format: .jpeg, shade: Double(index) / 9)
        }
        await model.add(folder: library.root)
        try await waitUntil { model.photos.count == photoCount && model.activeRun == nil }
        model.applySemanticModelReadiness(.ready)
        model.applyContentSearchModelAvailability(.ready)
        if attachContentSearch {
            ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
        }
        return (model, library, support, tracker)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
        }
        XCTAssertTrue(condition())
    }

    func testExplicitStartProgressAndCancelWithBarrierEncoder() async throws {
        let barrier = SignallingBarrierSemanticImageEncoder()
        let entered = EncodeInvocationTracker()
        barrier.onEncodeEntered { entered.recordEncode() }
        let (model, library, support, _) = try await makeHost(photoCount: 2) { _ in barrier }
        defer {
            barrier.releaseBarrier()
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }
        XCTAssertEqual(model.semanticIndexingStatus.phase, .idle)
        model.beginContentSearchLibraryAnalysis()
        try await waitUntil { entered.encodeCallCount >= 1 }
        model.cancelContentSearchLibraryAnalysis()
        barrier.releaseBarrier()
        try await waitUntil { model.semanticIndexingStatus.phase == .idle }
        XCTAssertGreaterThanOrEqual(entered.encodeCallCount, 1)
    }

    func testStartBlockedMessagesArePublishedInFrench() async throws {
        let (model, library, support, _) = try await makeHost(photoCount: 1, attachContentSearch: false)
        defer {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }
        model.setFilterSearchMode(.content)
        model.applyContentSearchModelAvailability(.absent)
        model.beginContentSearchLibraryAnalysis()
        XCTAssertEqual(model.contentSearchAnalysisStartBlockedMessage, ContentSearchText.Analysis.modelUnavailable)
        model.applyContentSearchModelAvailability(.ready)
        model.beginContentSearchLibraryAnalysis()
        XCTAssertNil(model.contentSearchAnalysisStartBlockedMessage)
    }

    func testValidateDoesNotAutoStartIndexing() async throws {
        let tracker = EncodeInvocationTracker()
        let (model, library, support, _) = try await makeHost(photoCount: 2) { _ in
            TrackingSemanticImageEncoder(tracker: tracker)
        }
        defer {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }
        model.validateContentSearch(description: "descrire")
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        XCTAssertEqual(tracker.encodeCallCount, 0)
        XCTAssertEqual(model.semanticIndexingStatus.phase, .idle)
    }

    /// V-44-13 / amendement V-24 : pas de départ immédiat à l’ouverture du mode Contenu ; le départ auto conditionnel est dans `SemanticAutoStartTests`.
    func testLaunchDoesNotAutoStartIndexingImmediately() async throws {
        let tracker = EncodeInvocationTracker()
        let (model, library, support, _) = try await makeHost(photoCount: 1) { _ in
            TrackingSemanticImageEncoder(tracker: tracker)
        }
        defer {
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }
        XCTAssertEqual(model.semanticIndexingStatus.phase, .idle)
        XCTAssertEqual(tracker.encodeCallCount, 0)
        XCTAssertEqual(model.contentSearchModelAvailability, .ready)
        model.setFilterSearchMode(.content)
        model.refreshContentSearchPanelPresentation()
        XCTAssertNotEqual(
            model.contentSearchPanelPresentation,
            .noModel,
            "le démarrage ne propose pas d'importer un modèle"
        )
    }

    func testSearchPossibleWhileIndexingBlocked() async throws {
        let barrier = SignallingBarrierSemanticImageEncoder()
        let entered = EncodeInvocationTracker()
        barrier.onEncodeEntered { entered.recordEncode() }
        let (model, library, support, _) = try await makeHost(photoCount: 2) { _ in barrier }
        defer {
            barrier.releaseBarrier()
            model.shutDown()
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }
        model.beginContentSearchLibraryAnalysis()
        try await waitUntil { entered.encodeCallCount >= 1 }
        barrier.releaseBarrier()
        try await waitUntil {
            if case let .running(done, total) = model.semanticIndexingStatus.phase,
               done >= 1, total >= 2
            {
                return true
            }
            return false
        }
        barrier.resetBarrier()
        model.validateContentSearch(description: "mi-parcours")
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        if case .result = model.contentSearch {} else {
            XCTFail("résultat attendu avec une photo analysée pendant le blocage sur la seconde")
        }
        barrier.releaseBarrier()
    }
}