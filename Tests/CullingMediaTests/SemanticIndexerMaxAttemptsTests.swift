import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticIndexerMaxAttemptsTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testThreeFailuresReachMaxAttemptsThenNoFurtherEncode() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 1)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let encoder = FailingSemanticImageEncoder()
        encoder.failAssetIDs = [photos[0].id]
        var indexer = SemanticIndexer()
        indexer.testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 3, minBackoffSeconds: 0)

        for _ in 0..<3 {
            _ = await indexer.run(
                catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
                vectorSpace: .testMockV1, encoder: encoder, assetIDs: photos.map(\.id),
                progress: { _, _ in }
            )
        }
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let row = try XCTUnwrap(try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id))
        XCTAssertEqual(row.state, .failed)
        XCTAssertEqual(row.attemptCount, 3)

        let counting = CountingSemanticImageEncoder()
        _ = await indexer.run(
            catalog: store.catalog, library: disk.library, libraryRoot: disk.root,
            vectorSpace: space, encoder: counting, assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        XCTAssertEqual(counting.callCount, 0)
        XCTAssertEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.state,
            .unsupported
        )
    }

}