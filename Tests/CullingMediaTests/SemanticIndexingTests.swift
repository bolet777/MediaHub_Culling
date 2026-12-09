import CullingCore
import CullingTestSupport
import XCTest
@testable import CullingCore
@testable import CullingMedia

final class SemanticIndexingTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testPathChangeThenReindexServesVectorForNewBinding() async throws {
        let library = try store.addLibrary()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/original.jpg", fileExtension: "jpg",
                byteSize: 42, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            ),
        ], inLibrary: library.id)
        let photo = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first)
        let space = SemanticVectorSpace.prototypeV1
        let encoder = DeterministicSemanticImageEncoder()
        let indexer = SemanticIndexer()

        _ = await indexer.run(
            catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
            encoder: encoder, assetIDs: [photo.id], progress: { _, _ in }
        )
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let firstVector = try XCTUnwrap(try index.servedEmbedding(
            assetID: photo.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photo
        ))

        try store.rawExecute("""
            UPDATE src_asset SET rel_path = 'p/renamed.jpg' WHERE id = \(photo.id)
            """)
        let renamed = try XCTUnwrap(try store.catalog.photo(id: photo.id))
        XCTAssertNil(try index.servedEmbedding(
            assetID: photo.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: renamed
        ))

        let counting = CountingSemanticImageEncoder()
        _ = await indexer.run(
            catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
            encoder: counting, assetIDs: [photo.id], progress: { _, _ in }
        )
        XCTAssertEqual(counting.callCount, 1)
        let secondVector = try XCTUnwrap(try index.servedEmbedding(
            assetID: photo.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: renamed
        ))
        XCTAssertNotEqual(firstVector, secondVector)
        let stored = try index.storedEmbedding(assetID: photo.id, vectorSpaceID: space.id)
        XCTAssertEqual(stored?.relativePath, "p/renamed.jpg")
    }

    func testIndexerIdempotentSecondPassSkipsEncoder() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let counting = CountingSemanticImageEncoder()
        let indexer = SemanticIndexer()

        let first = await indexer.run(
            catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
            encoder: counting, assetIDs: photos.map(\.id), progress: { _, _ in }
        )
        XCTAssertEqual(first, .completed(encoded: 2, skipped: 0))
        XCTAssertEqual(counting.callCount, 2)

        counting.resetCount()
        let second = await indexer.run(
            catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
            encoder: counting, assetIDs: photos.map(\.id), progress: { _, _ in }
        )
        XCTAssertEqual(second, .completed(encoded: 0, skipped: 2))
        XCTAssertEqual(counting.callCount, 0)
    }

    func testCancellationReturnsCancelledOutcome() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(50, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let encoder = DeterministicSemanticImageEncoder()
        let indexer = SemanticIndexer()

        let task = Task {
            await indexer.run(
                catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
                encoder: encoder, assetIDs: photos.map(\.id), progress: { _, _ in }
            )
        }
        try await Task.sleep(nanoseconds: 1_000_000)
        task.cancel()
        let outcome = await task.value
        guard case let .cancelled(encoded, _) = outcome else {
            return XCTFail("expected cancelled, got \(outcome)")
        }
        XCTAssertLessThan(encoded, 50)
    }

    func testCapturePairRegroupDoesNotInvalidateJPEGVector() async throws {
        let library = try store.addLibrary()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/shot.jpg", fileExtension: "jpg",
                byteSize: 100, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            ),
            DiscoveredPhoto(
                relativePath: "p/shot.dng", fileExtension: "dng",
                byteSize: 200, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            ),
        ], inLibrary: library.id)
        try store.catalog.syncCapturePairs(inLibrary: library.id)
        let photos = try store.catalog.photos(inLibrary: library.id)
        let jpeg = try XCTUnwrap(photos.first { $0.fileExtension == "jpg" })
        let space = SemanticVectorSpace.prototypeV1
        let encoder = DeterministicSemanticImageEncoder()
        let indexer = SemanticIndexer()

        _ = await indexer.run(
            catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
            encoder: encoder, assetIDs: [jpeg.id], progress: { _, _ in }
        )

        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: jpeg.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: jpeg
        ))

        XCTAssertTrue(try store.catalog.setCapturePairSeparated(
            true, libraryID: library.id, folderKey: "p", stemKey: "shot"
        ))

        let jpegAfter = try XCTUnwrap(try store.catalog.photo(id: jpeg.id))
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: jpeg.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: jpegAfter
        ))
    }

    func testDiskFullDuringIndexingMarksFailure() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let encoder = DeterministicSemanticImageEncoder()
        var indexer = SemanticIndexer()
        indexer.testingSimulateDiskFull = true
        let outcome = await indexer.run(
            catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
            encoder: encoder, assetIDs: photos.map(\.id), progress: { _, _ in }
        )
        guard case .indexFailed(let encoded, let message) = outcome else {
            return XCTFail("expected indexFailed")
        }
        XCTAssertEqual(encoded, 0)
        XCTAssertEqual(message, "disk full")
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let stored = try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)
        XCTAssertNotEqual(stored?.state, .valid)
        XCTAssertNil(stored?.vector)
    }

    func testRebuildAfterEraseWithMockEncoder() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        XCTAssertEqual(
            try SemanticIndexErasure.erase(catalog: store.catalog, closing: index),
            .erased
        )
        _ = await SemanticIndexer().run(
            catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        let rebuilt = try SemanticIndex.openOrCreate(catalog: store.catalog)
        for photo in photos {
            XCTAssertNotNil(try rebuilt.servedEmbedding(
                assetID: photo.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photo
            ))
        }
    }

    func testCatalogDecisionsUnchangedAfterIndexEraseAndRebuild() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 3)
        let library = disk.library
        let photos = try store.catalog.photos(inLibrary: library.id)
        let photoHashesBefore = try store.sha256Fingerprints(of: disk.fileURLs)
        let before = try store.catalogContentFingerprint()
        let space = SemanticVectorSpace.prototypeV1
        _ = await SemanticIndexer().run(
            catalog: store.catalog, library: library, libraryRoot: disk.root, vectorSpace: space,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: space)
        XCTAssertEqual(
            try SemanticIndexErasure.erase(catalog: store.catalog, closing: index),
            .erased
        )
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        _ = await SemanticIndexer().run(
            catalog: store.catalog, library: library, libraryRoot: disk.root, vectorSpace: space,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        let after = try store.catalogContentFingerprint()
        XCTAssertEqual(after.sha256, before.sha256)
        XCTAssertEqual(after.decisions, before.decisions)
        let photoHashesAfter = try store.sha256Fingerprints(of: disk.fileURLs)
        XCTAssertEqual(photoHashesAfter, photoHashesBefore)
    }

    func testEraseRefusesLiveEncodingRegistryWithoutBypass() throws {
        SemanticIndexErasure.installCoordinationIfNeeded()
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .prototypeV1)
        let session = UUID()
        SemanticEncodingSessionRegistry.shared.register(session)
        defer { SemanticEncodingSessionRegistry.shared.unregister(session) }
        XCTAssertThrowsError(try SemanticIndexErasure.erase(catalog: store.catalog, closing: index)) { error in
            guard case .eraseRefusedActiveSessions(let set) = error as? SemanticIndexError else {
                return XCTFail("wrong error \(error)")
            }
            XCTAssertEqual(set, [session])
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: index.databaseURL.path))
    }

    func testEncodingFailureRecordsStateAndFinalProgress() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let failing = FailingSemanticImageEncoder()
        failing.failAssetIDs = [photos[0].id]
        var lastProgress = (0, 0)
        _ = await SemanticIndexer().run(
            catalog: store.catalog, library: library, libraryRoot: store.indexerRoot(for: library), vectorSpace: space,
            encoder: failing, assetIDs: photos.map(\.id),
            progress: { done, total in lastProgress = (done, total) }
        )
        XCTAssertEqual(lastProgress.0, 2)
        XCTAssertEqual(lastProgress.1, 2)
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let failed = try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)
        XCTAssertEqual(failed?.state, .failed)
        XCTAssertNotNil(failed?.failureReason)
        let photo1 = try XCTUnwrap(try store.catalog.photo(id: photos[1].id))
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: photos[1].id,
            context: SemanticTestSupport.serveContext(space: space, library: library),
            photoInCatalog: photo1
        ))
    }

    func testBindingChangeReencodesAfterUnsupportedMaxAttempts() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 1)
        let library = disk.library
        let photo = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first)
        let space = SemanticVectorSpace.testMockV1
        let failing = FailingSemanticImageEncoder()
        failing.failAssetIDs = [photo.id]
        var indexer = SemanticIndexer()
        indexer.testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 1, minBackoffSeconds: 3600)
        for _ in 0..<2 {
            _ = await indexer.run(
                catalog: store.catalog,
                library: library,
                libraryRoot: disk.root,
                vectorSpace: space,
                encoder: failing,
                assetIDs: [photo.id],
                progress: { _, _ in }
            )
        }
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let blocked = try XCTUnwrap(try index.storedEmbedding(assetID: photo.id, vectorSpaceID: space.id))
        XCTAssertEqual(blocked.state, .unsupported)

        let replaced = Data("culling-replaced-at-same-path-\(UUID().uuidString)".utf8)
        try replaced.write(to: disk.fileURLs[0])
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: photo.relativePath,
                fileExtension: photo.fileExtension,
                byteSize: Int64(replaced.count),
                modifiedAt: Date(),
                state: .present
            ),
        ], inLibrary: library.id)
        let updated = try XCTUnwrap(try store.catalog.photo(id: photo.id))

        _ = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: disk.root,
            vectorSpace: space,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: [updated.id],
            progress: { _, _ in }
        )
        XCTAssertEqual(
            try index.storedEmbedding(assetID: photo.id, vectorSpaceID: space.id)?.state,
            .valid
        )
    }

    func testSerializerPreventsParallelIndexerRuns() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(4, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let encoder = DeterministicSemanticImageEncoder()
        let indexer = SemanticIndexer()
        let gate = LockedFlag()

        async let first: Void = withTaskGroup(of: Void.self) { group in
            group.addTask {
                _ = await indexer.run(
                    catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                    encoder: encoder, assetIDs: [photos[0].id, photos[1].id],
                    progress: { _, _ in gate.raise() }
                )
            }
            group.addTask {
                while !gate.isRaised { await Task.yield() }
                _ = await indexer.run(
                    catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                    encoder: encoder, assetIDs: [photos[2].id, photos[3].id],
                    progress: { _, _ in }
                )
            }
            await group.waitForAll()
        }
        await first
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        XCTAssertEqual(try index.countEmbeddings(inState: .valid, vectorSpaceID: space.id), 4)
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var raised = false
    var isRaised: Bool {
        lock.lock()
        defer { lock.unlock() }
        return raised
    }

    func raise() {
        lock.lock()
        raised = true
        lock.unlock()
    }
}