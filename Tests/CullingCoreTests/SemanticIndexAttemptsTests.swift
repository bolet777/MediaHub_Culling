import CullingCore
import CullingTestSupport
import XCTest

final class SemanticIndexAttemptsTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testBeginEncodingPreservesAttemptCountForSameBinding() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogInstanceID = try store.catalog.catalogInstanceID()

        var capture = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id,
            catalogInstanceID: catalogInstanceID, encodingSessionID: UUID()
        )
        XCTAssertEqual(try index.commitFailed(capture: capture, reason: "e1"), .failedRecorded)

        capture = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id,
            catalogInstanceID: catalogInstanceID, encodingSessionID: UUID()
        )
        let row = try XCTUnwrap(try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id))
        XCTAssertEqual(row.state, .inProgress)
        XCTAssertEqual(row.attemptCount, 1)
        XCTAssertEqual(try index.commitFailed(capture: capture, reason: "e2"), .failedRecorded)
        XCTAssertEqual(
            try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.attemptCount, 2
        )
    }

    func testRevertEncodingToPendingDoesNotIncrementAttempts() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogInstanceID = try store.catalog.catalogInstanceID()

        for _ in 0..<3 {
            let capture = try index.beginEncoding(
                photo: photos[0], vectorSpaceID: space.id,
                catalogInstanceID: catalogInstanceID, encodingSessionID: UUID()
            )
            XCTAssertEqual(try index.revertEncodingToPending(capture: capture), .cancelled)
            let row = try XCTUnwrap(try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id))
            XCTAssertEqual(row.state, .pending)
            XCTAssertEqual(row.attemptCount, 0)
        }
    }

    func testLateFailureSupersededAfterNewerEncodingAttempt() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogInstanceID = try store.catalog.catalogInstanceID()

        let first = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id,
            catalogInstanceID: catalogInstanceID, encodingSessionID: UUID()
        )
        _ = try index.beginEncoding(
            photo: photos[0], vectorSpaceID: space.id,
            catalogInstanceID: catalogInstanceID, encodingSessionID: UUID()
        )
        XCTAssertEqual(try index.commitFailed(capture: first, reason: "late"), .superseded)
    }
}