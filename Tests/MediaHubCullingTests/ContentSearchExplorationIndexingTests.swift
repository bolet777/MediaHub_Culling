import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchExplorationIndexingTests: XCTestCase {
    override func tearDown() {
        let semaphore = DispatchSemaphore(value: 0)
        Task {
            await BackgroundWorkAdmission.shared.testing_reset()
            await SemanticHeavyEncodingLimiter.shared.testing_reset()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 2)
    }

    func testPanelShowsExplorationWaitAndIndexesAllPhotosAfterDiscovery() async throws {
        let host = try await Host.make(initialPhotos: 2)
        defer { host.close() }
        await BackgroundWorkAdmission.shared.discoveryBegan()
        defer { Task { await BackgroundWorkAdmission.shared.discoveryEnded() } }

        host.model.testingSetDiscoveryStatusForContentSearch(.running(found: 2))
        host.model.setFilterSearchMode(.content)
        host.model.applySemanticModelReadiness(.ready)
        host.model.applyContentSearchModelAvailability(.ready)

        host.model.beginContentSearchLibraryAnalysis()
        host.model.refreshContentSearchPanelPresentation()
        XCTAssertEqual(
            host.model.contentSearchState.contentSearchPanelPresentation,
            .analysisWaitingForExploration(photosFound: "2 photos trouvées")
        )

        try host.insertPhotos(startingAt: 3, count: 6)
        host.model.testingSetDiscoveryStatusForContentSearch(.running(found: 8))
        host.model.refreshContentSearchPanelPresentation()
        XCTAssertEqual(
            host.model.contentSearchState.contentSearchPanelPresentation,
            .analysisWaitingForExploration(photosFound: "8 photos trouvées")
        )

        await BackgroundWorkAdmission.shared.discoveryEnded()
        try await host.waitUntilIndexingFinished()
        XCTAssertEqual(try host.indexedPhotoCount(), 8)
    }

    func testPanelAccessibilityWhileWaitingForExploration() async throws {
        let host = try await Host.make(initialPhotos: 1)
        defer { host.close() }
        await BackgroundWorkAdmission.shared.discoveryBegan()
        defer { Task { await BackgroundWorkAdmission.shared.discoveryEnded() } }
        host.model.testingSetDiscoveryStatusForContentSearch(.running(found: 1))
        host.model.setFilterSearchMode(.content)
        host.model.applySemanticModelReadiness(.ready)
        host.model.applyContentSearchModelAvailability(.ready)
        host.model.beginContentSearchLibraryAnalysis()
        host.model.refreshContentSearchPanelPresentation()
        XCTAssertEqual(
            host.model.contentSearchState.contentSearchPanelPresentation,
            .analysisWaitingForExploration(photosFound: "1 photo trouvée")
        )
        await BackgroundWorkAdmission.shared.discoveryEnded()
    }
}

@MainActor
private struct Host {
    let support: URL
    let library: TemporaryLibrary
    let model: AppModel
    let libraryID: Int64

    static func make(initialPhotos: Int) async throws -> Host {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("cs-explore-index-\(UUID().uuidString)")
        let library = try TemporaryLibrary(prefix: "cs-explore-index-lib")
        for index in 0..<initialPhotos {
            try library.addImage(
                String(format: "2024/01/p-%02d.jpg", index + 1),
                format: .jpeg,
                shade: Double(index) / 9
            )
        }
        let preferences = UserDefaults(suiteName: "cs-explore-index-\(UUID().uuidString)")!
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        try await waitUntil { model.photos.count == initialPhotos && model.libraryRun.activeRun == nil }
        guard let libraryID = model.selectedLibraryID else { throw XCTSkip("bibliothèque absente") }
        return Host(support: support, library: library, model: model, libraryID: libraryID)
    }

    func insertPhotos(startingAt start: Int, count: Int) throws {
        guard let catalog = model.catalog else { throw CancellationError() }
        let batch = (0..<count).map { offset in
            let index = start + offset
            return DiscoveredPhoto(
                relativePath: String(format: "2024/01/extra-%02d.jpg", index),
                fileExtension: "jpg",
                byteSize: 12_000 + Int64(index),
                modifiedAt: Date(timeIntervalSince1970: Double(index + 120)),
                state: .present
            )
        }
        try catalog.upsertPhotos(batch, inLibrary: libraryID)
    }

    func indexedPhotoCount() throws -> Int {
        let catalog = try XCTUnwrap(model.catalog)
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        let library = try XCTUnwrap(try catalog.library(id: libraryID))
        let ctx = SemanticTestSupport.serveContext(space: space, library: library)
        let photos = try catalog.photos(inLibrary: libraryID)
        return photos.reduce(into: 0) { count, photo in
            if (try? index.servedEmbedding(assetID: photo.id, context: ctx, photoInCatalog: photo)) != nil {
                count += 1
            }
        }
    }

    func waitUntilIndexingFinished(timeout: TimeInterval = 12) async throws {
        try await Self.waitUntil(timeout: timeout) {
            model.semanticIndexingStatus.phase == .idle && (model.semanticSession.runScope?.activeCount ?? 0) == 0
        }
    }

    func close() {
        model.shutDown()
        library.remove()
        try? FileManager.default.removeItem(at: support)
    }

    static func waitUntil(timeout: TimeInterval = 10, _ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
        }
        XCTAssertTrue(condition())
    }
}