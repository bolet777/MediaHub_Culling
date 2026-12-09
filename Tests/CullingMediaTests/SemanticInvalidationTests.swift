import CullingCore
import CullingTestSupport
import XCTest
@testable import CullingMedia

final class SemanticInvalidationTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

  private func rawEmbeddingState(assetID: Int64, vectorSpaceID: String) throws -> String? {
        let instance = try store.catalog.catalogInstanceID()
        let semanticURL = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instance, in: store.directory
        )
        let rows = try TestCatalog.rawQuery(
            """
            SELECT state FROM ai_embedding
            WHERE asset_id = \(assetID) AND vector_space_id = '\(vectorSpaceID)'
            """,
            at: semanticURL
        )
        return rows.first?.first
    }

    override func tearDown() {
        store?.remove()
        store = nil
        let semaphore = DispatchSemaphore(value: 0)
        Task {
            await SemanticHeavyEncodingLimiter.shared.testing_reset()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 2)
    }

    func testBindingDriftMarksStale() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0x01)
        )
        try store.rawExecute("""
            UPDATE src_asset SET rel_path = 'p/other.jpg' WHERE id = \(photos[0].id)
            """)
        let moved = try XCTUnwrap(try store.catalog.photo(id: photos[0].id))
        XCTAssertTrue(try index.markStaleIfBindingDrift(
            assetID: moved.id, vectorSpaceID: space.id, photo: moved
        ))
        XCTAssertEqual(
            try index.storedEmbedding(assetID: moved.id, vectorSpaceID: space.id)?.state,
            .stale
        )
    }

    func testLateCommitSupersededAfterSecondBegin() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let instance = try store.catalog.catalogInstanceID()
        let session = UUID()
        let first = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id, catalogInstanceID: instance,
            encodingSessionID: session
        )
        _ = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id, catalogInstanceID: instance,
            encodingSessionID: session
        )
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 0x02)
        let late = try index.commitValid(
            capture: first,
            vector: vector,
            expectedVectorByteCount: space.vectorByteLength,
            currentPhoto: photos[0],
            isCancelled: false
        )
        XCTAssertEqual(late, .superseded)
        XCTAssertNotEqual(try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state, .valid)
    }

    func testNewerCommitWinsPreservedOverLateSuperseded() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let instance = try store.catalog.catalogInstanceID()
        let session = UUID()
        let first = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id, catalogInstanceID: instance,
            encodingSessionID: session
        )
        let second = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id, catalogInstanceID: instance,
            encodingSessionID: session
        )
        let good = try SemanticTestSupport.mockValidVector(space: space, seed: 0x03)
        XCTAssertEqual(try index.commitValid(
            capture: second,
            vector: good,
            expectedVectorByteCount: space.vectorByteLength,
            currentPhoto: photos[0],
            isCancelled: false
        ), .committed)
        XCTAssertEqual(try index.commitValid(
            capture: first,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0xFF),
            expectedVectorByteCount: space.vectorByteLength,
            currentPhoto: photos[0],
            isCancelled: false
        ), .superseded)
        XCTAssertEqual(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photos[0]
        ), good)
    }

    func testSourceChangeDuringBarrierRejectsThenReindexes() async throws {
        let library = try store.addLibrary()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/hold.jpg", fileExtension: "jpg",
                byteSize: 50, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            ),
        ], inLibrary: library.id)
        let photo = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first)
        let space = SemanticVectorSpace.prototypeV1
        let barrier = BarrierSemanticImageEncoder()
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let task = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: barrier, assetIDs: [photo.id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)
        try store.rawExecute("""
            UPDATE src_asset SET rel_path = 'p/moved.jpg' WHERE id = \(photo.id)
            """)
        barrier.releaseBarrier()
        let firstOutcome = await task.value
        XCTAssertEqual(firstOutcome, .completed(encoded: 0, skipped: 0))
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let renamed = try XCTUnwrap(try store.catalog.photo(id: photo.id))
        XCTAssertNil(try index.servedEmbedding(
            assetID: photo.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: renamed
        ))
        _ = await SemanticIndexer().run(
            catalog: store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
            encoder: DeterministicSemanticImageEncoder(), assetIDs: [photo.id],
            progress: { _, _ in }
        )
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: photo.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: renamed
        ))
    }

    func testPhotoRemovedDuringBarrierRejectsCommit() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let barrier = BarrierSemanticImageEncoder()
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let task = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: barrier, assetIDs: [photos[0].id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)
        try store.rawExecute("DELETE FROM src_asset WHERE id = \(photos[0].id)")
        barrier.releaseBarrier()
        _ = await task.value
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        XCTAssertNotEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state,
            .valid
        )
    }

    func testMarkAllStaleOnVectorSpaceChange() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let spaceA = SemanticVectorSpace.prototypeV1
        var spaceB = spaceA
        spaceB.id = "msiglip-test-space-b"
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: spaceA)
        try index.register(vectorSpace: spaceB)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: spaceA.id,
            vector: try SemanticTestSupport.mockValidVector(space: spaceA, seed: 0x04)
        )
        XCTAssertEqual(try index.markAllStale(vectorSpaceID: spaceA.id), 1)
        XCTAssertEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: spaceA.id)?.state,
            .stale
        )
    }

    func testFingerprintChangeDuringBarrierRejectsThenReindexes() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let barrier = BarrierSemanticImageEncoder()
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let task = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: barrier, assetIDs: [photos[0].id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: photos[0].relativePath,
                fileExtension: "jpg",
                byteSize: photos[0].byteSize + 99,
                modifiedAt: photos[0].modifiedAt,
                state: .present
            ),
        ], inLibrary: library.id)
        barrier.releaseBarrier()
        let firstOutcome = await task.value
        XCTAssertEqual(firstOutcome, .completed(encoded: 0, skipped: 0))
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let bumped = try XCTUnwrap(try store.catalog.photo(id: photos[0].id))
        XCTAssertNil(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: bumped
        ))
        _ = await SemanticIndexer().run(
            catalog: store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
            encoder: DeterministicSemanticImageEncoder(), assetIDs: [photos[0].id],
            progress: { _, _ in }
        )
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: bumped
        ))
    }

    func testLibraryChangeDuringBarrierRejectsCommit() async throws {
        let libraryA = try store.addLibrary(name: "A")
        let libraryB = try store.addLibrary(name: "B")
        let photos = try store.insertPhotos(1, inLibrary: libraryA.id)
        let space = SemanticVectorSpace.prototypeV1
        try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let barrier = BarrierSemanticImageEncoder()
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let task = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: libraryA,
                libraryRoot: self.store.indexerRoot(for: libraryA), vectorSpace: space,
                encoder: barrier, assetIDs: [photos[0].id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)
        try store.rawExecute("""
            UPDATE src_asset SET root_id = \(libraryB.id) WHERE id = \(photos[0].id)
            """)
        barrier.releaseBarrier()
        _ = await task.value
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let moved = try XCTUnwrap(try store.catalog.photo(id: photos[0].id))
        XCTAssertNil(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: libraryB), photoInCatalog: moved
        ))
        XCTAssertNotEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state,
            .valid
        )
    }

    func testCancellationDuringBarrierDoesNotPublishValid() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let barrier = BarrierSemanticImageEncoder()
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let task = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: barrier, assetIDs: [photos[0].id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)
        task.cancel()
        barrier.releaseBarrier()
        let outcome = await task.value
        guard case .cancelled = outcome else {
            return XCTFail("expected cancelled, got \(outcome)")
        }
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let photo = try XCTUnwrap(try store.catalog.photo(id: photos[0].id))
        XCTAssertNil(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photo
        ))
    }

    func testMarkAllStaleDuringBarrierRejectsLateCommit() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let barrier = BarrierSemanticImageEncoder()
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let task = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: barrier, assetIDs: [photos[0].id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        _ = try index.markAllStale(vectorSpaceID: space.id)
        barrier.releaseBarrier()
        let outcome = await task.value
        XCTAssertEqual(outcome, .completed(encoded: 0, skipped: 0))
        let current = try XCTUnwrap(try store.catalog.photo(id: photos[0].id))
        XCTAssertNil(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: current
        ))
        XCTAssertNotEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state,
            .valid
        )
    }

    func testVectorSpaceChangeLateWorkNotServedAsCurrent() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let spaceA = SemanticVectorSpace.prototypeV1
        var spaceB = spaceA
        spaceB.id = "msiglip-test-space-b-late"
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: spaceA)
        try index.register(vectorSpace: spaceB)

        let barrier = BarrierSemanticImageEncoder(space: spaceA)
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let staleTask = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: spaceA,
                encoder: barrier, assetIDs: [photos[0].id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)
        _ = try index.markAllStale(vectorSpaceID: spaceA.id)
        barrier.releaseBarrier()
        let staleOutcome = await staleTask.value
        XCTAssertEqual(staleOutcome, .completed(encoded: 0, skipped: 0))
        XCTAssertNil(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: spaceA, library: library), photoInCatalog: photos[0]
        ))

        _ = await SemanticIndexer().run(
            catalog: store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: spaceB,
            encoder: DeterministicSemanticImageEncoder(space: spaceB),
            assetIDs: [photos[0].id],
            progress: { _, _ in }
        )
        XCTAssertNil(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: spaceA, library: library), photoInCatalog: photos[0]
        ))
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: spaceB, library: library), photoInCatalog: photos[0]
        ))
    }

    func testQueuedPhotoUsesLiveCatalogBehindBarrier() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let barrier = FirstEncodeBarrierSemanticImageEncoder()
        addTeardownBlock { barrier.releaseBarrier() }
        let firstPhotoID = photos[0].id
        let encoding = expectation(description: "encoding-first-photo")
        encoding.assertForOverFulfill = false
        // Un seul worker : la 2e photo doit rester en file derrière la barrière de la 1re.
        var indexer = SemanticIndexer()
        indexer.testingWorkerCount = 1
        let task = Task { [indexer] in
            await indexer.run(
                catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: barrier, assetIDs: photos.map(\.id),
                publish: { status in
                    if case .encoding(let assetID, _, _) = status.phase, assetID == firstPhotoID {
                        encoding.fulfill()
                    }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 5)
        let secondID = photos[1].id
        try store.rawExecute("""
            UPDATE src_asset SET rel_path = 'p/IMG_queued_moved.jpg' WHERE id = \(secondID)
            """)
        barrier.releaseBarrier()
        _ = await task.value
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let secondLive = try XCTUnwrap(try store.catalog.photo(id: secondID))
        XCTAssertEqual(secondLive.relativePath, "p/IMG_queued_moved.jpg")
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: secondID, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: secondLive
        ))
        XCTAssertEqual(
            try index.storedEmbedding(assetID: secondID, vectorSpaceID: space.id)?.relativePath,
            "p/IMG_queued_moved.jpg"
        )
    }

    func testConcurrentRunDoesNotResetLiveInProgress() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let barrier = BarrierSemanticImageEncoder()
        addTeardownBlock { barrier.releaseBarrier() }
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let blocked = Task {
            await SemanticIndexer().run(
                catalog: store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: barrier, assetIDs: [photos[0].id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)

        let followUp = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: library,
                libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: DeterministicSemanticImageEncoder(),
                assetIDs: [photos[1].id],
                progress: { _, _ in }
            )
        }

        let stallDeadline = Date().addingTimeInterval(2)
        var sawFirstStillInProgress = false
        while Date() < stallDeadline {
            if try rawEmbeddingState(assetID: photos[0].id, vectorSpaceID: space.id) == "inProgress" {
                sawFirstStillInProgress = true
                break
            }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertTrue(sawFirstStillInProgress, "premier inProgress attendu pendant que le second attend le slot")
        XCTAssertEqual(
            try rawEmbeddingState(assetID: photos[0].id, vectorSpaceID: space.id),
            "inProgress"
        )

        barrier.releaseBarrier()
        _ = await blocked.value
        _ = await followUp.value
    }

    func testRecoverHoldsRegistryLockUntilDatabasePassCompletes() throws {
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let gate = DispatchSemaphore(value: 0)
        let recoverEntered = expectation(description: "recover-lock")
        SemanticEncodingSessionRegistry.shared.testingRecoverCoordinationGate = {
            recoverEntered.fulfill()
            gate.wait()
        }
        defer {
            SemanticEncodingSessionRegistry.shared.testingRecoverCoordinationGate = nil
            gate.signal()
        }
        let finished = expectation(description: "recover-done")
        DispatchQueue.global(qos: .userInitiated).async {
            _ = try? SemanticIndexingRecovery.recoverAbandonedInProgress(index: index, vectorSpaceID: space.id)
            finished.fulfill()
        }
        wait(for: [recoverEntered], timeout: 5)
        let registerFlag = LockedFlag()
        DispatchQueue.global(qos: .userInitiated).async {
            SemanticEncodingSessionRegistry.shared.register(UUID())
            registerFlag.raise()
        }
        Thread.sleep(forTimeInterval: 0.15)
        XCTAssertFalse(registerFlag.isRaised)
        gate.signal()
        wait(for: [finished], timeout: 5)
        XCTAssertTrue(registerFlag.isRaised)
    }

    func testRecoverPreservesLiveSessionDespiteOldUpdatedAt() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let instance = try store.catalog.catalogInstanceID()
        let session = UUID()
        SemanticEncodingSessionRegistry.shared.register(session)
        addTeardownBlock { SemanticEncodingSessionRegistry.shared.unregister(session) }
        _ = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id, catalogInstanceID: instance,
            encodingSessionID: session
        )
        try TestCatalog.rawExecute("""
            UPDATE ai_embedding SET updated_at = 0
            WHERE asset_id = \(photos[0].id) AND vector_space_id = '\(space.id)'
            """, at: index.databaseURL)
        XCTAssertEqual(
            try SemanticIndexingRecovery.recoverAbandonedInProgress(
                index: index, vectorSpaceID: space.id, preservingSessionIDs: [session]
            ),
            0
        )
        XCTAssertEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state,
            .inProgress
        )
        SemanticEncodingSessionRegistry.shared.unregister(session)
        XCTAssertEqual(
            try SemanticIndexingRecovery.recoverAbandonedInProgress(
                index: index, vectorSpaceID: space.id, preservingSessionIDs: []
            ),
            1
        )
        XCTAssertEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state,
            .pending
        )
    }

    func testLateEncodeFailureSupersededByNewerAttempt() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let instance = try store.catalog.catalogInstanceID()
        let session = UUID()
        let first = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id, catalogInstanceID: instance,
            encodingSessionID: session
        )
        _ = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id, catalogInstanceID: instance,
            encodingSessionID: session
        )
        XCTAssertEqual(try index.commitFailed(capture: first, reason: "late"), .superseded)
        XCTAssertEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state,
            .inProgress
        )
    }

    func testLateFailureDoesNotOverwriteValid() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 0x06)
        try index.storeValid(photo: photos[0], vectorSpaceID: space.id, vector: vector)
        XCTAssertFalse(try index.storeFailed(photo: photos[0], vectorSpaceID: space.id, reason: "late"))
        XCTAssertEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state,
            .valid
        )
        XCTAssertEqual(try index.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photos[0]
        ), vector)
    }

    func testInterleavedCatalogMutationNeverServedAsCurrent() async throws {
        let library = try store.addLibrary()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/interleave.jpg", fileExtension: "jpg",
                byteSize: 70, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            ),
        ], inLibrary: library.id)
        let photo = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first)
        let space = SemanticVectorSpace.prototypeV1
        try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let barrier = BarrierSemanticImageEncoder()
        let encoding = expectation(description: "encoding")
        encoding.assertForOverFulfill = false
        let task = Task {
            await SemanticIndexer().run(
                catalog: self.store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
                encoder: barrier, assetIDs: [photo.id],
                publish: { status in
                    if case .encoding = status.phase { encoding.fulfill() }
                },
                progress: { _, _ in }
            )
        }
        await fulfillment(of: [encoding], timeout: 2)
        try store.rawExecute("""
            UPDATE src_asset SET rel_path = 'p/wrong.jpg' WHERE id = \(photo.id)
            """)
        barrier.releaseBarrier()
        _ = await task.value
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let wrongPath = try XCTUnwrap(try store.catalog.photo(id: photo.id))
        XCTAssertEqual(wrongPath.relativePath, "p/wrong.jpg")
        XCTAssertNil(try index.servedEmbedding(
            assetID: photo.id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: wrongPath
        ))
        let stored = try index.storedEmbedding(assetID: photo.id, vectorSpaceID: space.id)
        XCTAssertNotEqual(stored?.state, .valid)
        if let binding = stored?.relativePath {
            XCTAssertNotEqual(binding, "p/wrong.jpg")
        }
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

extension SemanticInvalidationTests {
    func testPublishEncodingPhase() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        var phases: [SemanticIndexingStatus.Phase] = []
        _ = await SemanticIndexer().run(
            catalog: store.catalog, library: library, libraryRoot: self.store.indexerRoot(for: library), vectorSpace: space,
            encoder: DeterministicSemanticImageEncoder(), assetIDs: [photos[0].id],
            publish: { phases.append($0.phase) },
            progress: { _, _ in }
        )
        XCTAssertTrue(phases.contains { if case .encoding = $0 { return true }; return false })
        XCTAssertEqual(phases.last, .idle)
    }
}