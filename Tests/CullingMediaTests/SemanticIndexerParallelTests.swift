import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticIndexerParallelTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func setUp() async throws {
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        await SemanticHeavyEncodingLimiter.shared.testing_setMaxSlots(4)
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testParallelRunMatchesSequentialVectorsOnFixedSet() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 12)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let space = SemanticVectorSpace.testMockV1
        let ids = photos.map(\.id)

        var sequentialIndexer = SemanticIndexer()
        sequentialIndexer.testingWorkerCount = 1
        await SemanticHeavyEncodingLimiter.shared.testing_setMaxSlots(1)
        _ = await sequentialIndexer.run(
            catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
            vectorSpace: space, encoder: DeterministicSemanticImageEncoder(space: space),
            assetIDs: ids, progress: { _, _ in }
        )

        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let sequential = try ids.map { id in
            try XCTUnwrap(try index.storedEmbedding(assetID: id, vectorSpaceID: space.id)?.vector)
        }

        try SemanticIndexErasure.erase(catalog: store.catalog, closing: index)

        await SemanticHeavyEncodingLimiter.shared.testing_setMaxSlots(4)
        var parallelIndexer = SemanticIndexer()
        parallelIndexer.testingWorkerCount = 4
        _ = await parallelIndexer.run(
            catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
            vectorSpace: space, encoder: DeterministicSemanticImageEncoder(space: space),
            assetIDs: ids.shuffled(), progress: { _, _ in }
        )

        let reopened = try SemanticIndex.openOrCreate(catalog: store.catalog)
        for (offset, id) in ids.enumerated() {
            let vector = try XCTUnwrap(try reopened.storedEmbedding(assetID: id, vectorSpaceID: space.id)?.vector)
            XCTAssertEqual(vector, sequential[offset])
        }
    }

    func testParallelCancellationMidBatch() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 40)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let space = SemanticVectorSpace.testMockV1
        var indexer = SemanticIndexer()
        indexer.testingWorkerCount = 4

        let task = Task {
            await indexer.run(
                catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
                vectorSpace: space, encoder: DeterministicSemanticImageEncoder(space: space),
                assetIDs: photos.map(\.id),
                publish: { status in
                    guard case .encoding(_, let completed, _) = status.phase, completed >= 4 else { return }
                    withUnsafeCurrentTask { $0?.cancel() }
                },
                progress: { _, _ in }
            )
        }
        let outcome = await task.value
        guard case let .cancelled(encoded, _) = outcome else {
            return XCTFail("expected cancelled, got \(outcome)")
        }
        XCTAssertLessThan(encoded, photos.count)
    }

    func testOneFailureDoesNotStopOthers() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 6)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let space = SemanticVectorSpace.testMockV1
        let failID = photos[2].id
        let encoder = FailingSemanticImageEncoder(space: space)
        encoder.failAssetIDs = [failID]
        var indexer = SemanticIndexer()
        indexer.testingWorkerCount = 3

        let outcome = await indexer.run(
            catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
            vectorSpace: space, encoder: encoder,
            assetIDs: photos.map(\.id), progress: { _, _ in }
        )
        guard case let .completed(encoded, _) = outcome else {
            return XCTFail("expected completed, got \(outcome)")
        }
        XCTAssertEqual(encoded, photos.count - 1)

        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let failed = try XCTUnwrap(try index.storedEmbedding(assetID: failID, vectorSpaceID: space.id))
        XCTAssertEqual(failed.state, .failed)
        XCTAssertEqual(try index.countEmbeddings(inState: .valid, vectorSpaceID: space.id), photos.count - 1)
    }

    func testConcurrencyBoundRespected() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 16)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let space = SemanticVectorSpace.testMockV1
        let tracking = ConcurrentSemanticImageEncoder(space: space)
        var indexer = SemanticIndexer()
        indexer.testingWorkerCount = 4

        _ = await indexer.run(
            catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
            vectorSpace: space, encoder: tracking,
            assetIDs: photos.map(\.id), progress: { _, _ in }
        )
        XCTAssertLessThanOrEqual(tracking.maxObservedInFlight, 4)
    }
}