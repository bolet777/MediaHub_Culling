import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import GRDB
import XCTest

@MainActor
final class AppModelSemanticIndexingTests: XCTestCase {
    override func tearDown() {
        let semaphore = DispatchSemaphore(value: 0)
        Task {
            await SemanticHeavyEncodingLimiter.shared.testing_reset()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 2)
    }

    func testUnconfiguredModelDoesNotStartIndexing() async throws {
        let host = try SemanticAppTestHost(semanticServices: .productionUnconfigured())
        defer { host.close() }
        try await host.open(photoCount: 2)
        host.model.startSemanticIndexing()
        try await host.waitUntil {
            host.model.semanticModelReadiness == .unconfigured
                && host.model.semanticIndexingStatus.phase == .idle
        }
    }

    func testMockServicesPublishProgressForSelectedLibrary() async throws {
        let host = try SemanticAppTestHost()
        defer { host.close() }
        try await host.open(photoCount: 3)
        try host.assertLibraryReadyForSemanticIndexing(expectedPhotoCount: 3)
        host.model.startSemanticIndexing()
        try await host.waitUntilIndexingFinished()
        let catalog = try XCTUnwrap(host.model.catalog)
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let library = try XCTUnwrap(try catalog.library(id: libraryID))
        let photos = try catalog.photos(inLibrary: libraryID)
        XCTAssertEqual(photos.count, 3)
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: .testMockV1)
        defer { try? index.shutDown() }
        let ctx = SemanticTestSupport.serveContext(space: .testMockV1, library: library)
        for photo in photos {
            XCTAssertEqual(photo.state, .present)
            XCTAssertNotNil(try index.servedEmbedding(assetID: photo.id, context: ctx, photoInCatalog: photo))
        }
    }

    func testCancelWhileEncoderFactoryBlockedKeepsMainActorResponsive() async throws {
        let factory = BlockingSemanticEncoderFactory()
        let host = try SemanticAppTestHost(encoder: { catalog in try factory.makeEncoder(catalog: catalog) })
        defer { host.close() }
        try await host.open(photoCount: 1)
        host.model.startSemanticIndexing()
        try await host.waitUntil { factory.enteredFactory }
        let started = Date()
        host.model.cancelSemanticIndexing(keepingModelReadiness: true)
        XCTAssertEqual(host.model.semanticIndexingStatus.phase, .idle)
        XCTAssertLessThan(Date().timeIntervalSince(started), 0.5)
    }

    func testServedSemanticEmbeddingAfterIndexing() async throws {
        let host = try SemanticAppTestHost()
        defer { host.close() }
        try await host.open(photoCount: 2)
        try host.assertLibraryReadyForSemanticIndexing(expectedPhotoCount: 2)
        host.model.startSemanticIndexing()
        try await host.waitUntilIndexingFinished()
        let catalog = try XCTUnwrap(host.model.catalog)
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let photo = try XCTUnwrap(try catalog.photos(inLibrary: libraryID).first)
        let photoID = photo.id
        let embedding = try await host.model.servedSemanticEmbedding(assetID: photoID)
        XCTAssertNotNil(embedding)
    }

    func testServedSemanticEmbeddingNilAfterLibraryWithdrawal() async throws {
        let host = try SemanticAppTestHost()
        defer { host.close() }
        try await host.open(photoCount: 1)
        try host.assertLibraryReadyForSemanticIndexing(expectedPhotoCount: 1)
        host.model.startSemanticIndexing()
        try await host.waitUntilIndexingFinished()
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let photo = try XCTUnwrap(try host.model.catalog?.photos(inLibrary: libraryID).first)
        let photoID = photo.id
        let beforeWithdrawal = try await host.model.servedSemanticEmbedding(assetID: photoID)
        XCTAssertNotNil(beforeWithdrawal)
        host.model.requestLibraryWithdrawal(id: libraryID)
        host.model.confirmLibraryWithdrawal()
        let afterWithdrawal = try await host.model.servedSemanticEmbedding(assetID: photoID)
        XCTAssertNil(afterWithdrawal)
    }

    func testServedSemanticEmbeddingNilWhenLibraryWithdrawnDuringDatabaseBusy() async throws {
        try await assertServedEmbeddingDuringBusyBarrier(expectNil: true) { host, catalog, libraryID, photo in
            host.model.requestLibraryWithdrawal(id: libraryID)
            host.model.confirmLibraryWithdrawal()
            _ = try catalog.photo(id: photo.id)
        }
    }

    func testServedSemanticEmbeddingNilWhenSourceChangesDuringDatabaseBusy() async throws {
        try await assertServedEmbeddingDuringBusyBarrier(expectNil: true) { host, catalog, libraryID, photo in
            guard let library = try catalog.library(id: libraryID) else { return }
            try catalog.upsertPhotos([
                DiscoveredPhoto(
                    relativePath: photo.relativePath,
                    fileExtension: "jpg",
                    byteSize: photo.byteSize + 512,
                    modifiedAt: photo.modifiedAt,
                    state: .present
                ),
            ], inLibrary: library.id)
        }
    }

    func testServedSemanticEmbeddingReturnsVectorWhenContextStableDuringDatabaseBusy() async throws {
        try await assertServedEmbeddingDuringBusyBarrier(expectNil: false) { _, _, _, _ in }
    }

    func testServedSemanticEmbeddingNilWhenCatalogReplacedDuringDatabaseBusy() async throws {
        try await assertServedEmbeddingDuringBusyBarrier(expectNil: true) { host, _, _, _ in
            let replacement = try TestCatalog()
            defer { replacement.remove() }
            let folders = try XCTUnwrap(host.model.access?.folders)
            let access = LibraryAccess(catalog: replacement.catalog, folders: folders)
            host.model.testingReplaceCatalogForSemanticServeValidation(
                catalog: replacement.catalog, access: access
            )
        }
    }

    func testStaleCallbacksIgnoredAfterLibraryChange() async throws {
        let barrier = FirstEncodeBarrierSemanticImageEncoder()
        let host = try SemanticAppTestHost(encoder: { _ in barrier })
        defer {
            barrier.releaseBarrier()
            host.close()
        }
        try await host.open(photoCount: 2)
        try host.assertLibraryReadyForSemanticIndexing(expectedPhotoCount: 2)
        host.model.startSemanticIndexing()
        // Avec plusieurs workers le statut publié est « dernier écrit gagne » : on attend la barrière elle-même.
        try await host.waitUntil { barrier.isFirstEncodeBlocked }
        try await host.addSecondLibrary(photoCount: 1)
        barrier.releaseBarrier()
        try await host.waitUntilIndexingFinished()
    }

    private func assertServedEmbeddingDuringBusyBarrier(
        expectNil: Bool,
        duringBusy: (SemanticAppTestHost, Catalog, Int64, Photo) throws -> Void
    ) async throws {
        let host = try SemanticAppTestHost()
        defer { host.close() }
        try await host.open(photoCount: 1)
        try host.assertLibraryReadyForSemanticIndexing(expectedPhotoCount: 1)
        host.model.startSemanticIndexing()
        try await host.waitUntilIndexingFinished()

        let catalog = try XCTUnwrap(host.model.catalog)
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let photo = try XCTUnwrap(try catalog.photos(inLibrary: libraryID).first)

        let poolEntered = expectation(description: "pool open blocked")
        let releasePool = DispatchSemaphore(value: 0)
        let openerGate = NSLock()
        var openerSignaled = false
        var barrierInstalled = false
        defer {
            SemanticIndex.testingDatabasePoolOpener = nil
            if barrierInstalled {
                releasePool.signal()
            }
        }
        SemanticIndex.testingDatabasePoolOpener = { path, configuration in
            var shouldWait = false
            openerGate.lock()
            if !openerSignaled {
                openerSignaled = true
                shouldWait = true
                poolEntered.fulfill()
            }
            openerGate.unlock()
            if shouldWait {
                releasePool.wait()
            }
            return try DatabasePool(path: path, configuration: configuration)
        }
        barrierInstalled = true

        let readTask = Task { try await host.model.servedSemanticEmbedding(assetID: photo.id) }
        await fulfillment(of: [poolEntered], timeout: 3)
        try duringBusy(host, catalog, libraryID, photo)
        releasePool.signal()
        let served = try await readTask.value
        if expectNil {
            XCTAssertNil(served)
        } else {
            XCTAssertNotNil(served)
        }
    }
}

@MainActor
private final class SemanticAppTestHost {
    let support: URL
    let library: TemporaryLibrary
    let preferencesName: String
    private let semanticServices: SemanticIndexingServices
    private let encoderFactory: @Sendable (Catalog) throws -> any SemanticImageEncoding
    private(set) var model: AppModel!

    init(
        semanticServices: SemanticIndexingServices? = nil,
        encoder: @escaping @Sendable (Catalog) throws -> any SemanticImageEncoding = { _ in
            DeterministicSemanticImageEncoder()
        }
    ) throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-app-\(UUID().uuidString)")
        preferencesName = "semantic-app-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "semantic-app-lib")
        encoderFactory = encoder
        self.semanticServices = semanticServices ?? .testMock(encoder: encoderFactory)
    }

    func open(photoCount: Int) async throws {
        model = makeModel()
        await model.start()?.value
        for index in 0..<photoCount {
            try library.addImage("IMG_\(index).jpg", format: .jpeg, shade: Double(index) / 10)
        }
        await model.add(folder: library.root)
        try await waitUntil { self.model.photos.count == photoCount && self.model.activeRun == nil }
    }

    func addSecondLibrary(photoCount: Int) async throws {
        let other = try TemporaryLibrary(prefix: "semantic-app-other")
        defer { other.remove() }
        for index in 0..<photoCount {
            try other.addImage("O_\(index).jpg", format: .jpeg, shade: Double(index) / 8)
        }
        await model.add(folder: other.root)
        try await waitUntil { self.model.photos.count == photoCount && self.model.activeRun == nil }
    }

    func assertLibraryReadyForSemanticIndexing(expectedPhotoCount: Int) throws {
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let catalog = try XCTUnwrap(model.catalog)
        let library = try XCTUnwrap(try catalog.library(id: libraryID))
        XCTAssertEqual(library.state, .online)
        XCTAssertFalse(library.hidden)
        XCTAssertNotNil(model.sessions[libraryID])
        let photos = try catalog.photos(inLibrary: libraryID)
        XCTAssertEqual(photos.count, expectedPhotoCount)
        XCTAssertTrue(
            photos.allSatisfy { $0.state == .present },
            "photos non présentes: \(photos.map { "\($0.relativePath)=\($0.state)" })"
        )
    }

    func waitUntilIndexingFinished(timeout: TimeInterval = 8) async throws {
        try await waitUntil(timeout: timeout) {
            model.semanticIndexingStatus.phase == .idle
                && (model.semanticScope?.activeCount ?? 0) == 0
        }
    }

    func close() {
        model?.shutDown()
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func waitUntil(timeout: TimeInterval = 8, line: UInt = #line, _ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(condition(), "waitUntil timeout", line: line)
    }

    private func makeModel() -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: semanticServices,
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            chooseNotesActivation: { _ in true },
            chooseDecisionsActivation: { _ in true },
            chooseKeywordsActivation: { _ in true }
        )
        model.semanticSystemConditionMonitoring = SystemConditionMonitoring(
            thermal: FakeThermalStateProvider(thermalState: .nominal),
            power: FakePowerStateProvider()
        )
        model.testingSemanticAutoStartClock = FakeAutoStartClock()
        return model
    }
}