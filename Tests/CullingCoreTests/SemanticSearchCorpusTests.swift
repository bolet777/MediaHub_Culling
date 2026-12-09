import CullingCore
import CullingTestSupport
import XCTest

final class SemanticSearchCorpusTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
    }

    func testEquivalenceWithServedEmbeddingRecordOnMixedSet() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let otherLibrary = try store.addLibrary()
        let photos = try store.insertPhotos(6, inLibrary: library.id)
        let foreign = try store.insertPhotos(1, inLibrary: otherLibrary.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        let visible = Set([library.id])

        try commitValid(index: index, photo: photos[0], space: space, catalogID: catalogID, vector: try vector(seed: 1))
        try index.markUnsupported(photo: photos[1], vectorSpaceID: space.id, reason: "dng")

        let stalePhoto = photos[2]
        try commitValid(index: index, photo: stalePhoto, space: space, catalogID: catalogID, vector: try vector(seed: 2))
        try store.catalog.upsertPhotos(
            [DiscoveredPhoto(
                relativePath: stalePhoto.relativePath,
                fileExtension: stalePhoto.fileExtension,
                byteSize: stalePhoto.byteSize + 1,
                modifiedAt: stalePhoto.modifiedAt,
                state: stalePhoto.state
            )],
            inLibrary: library.id
        )

        let pendingCapture = try index.beginEncoding(
            photo: photos[3], vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: UUID()
        )
        _ = try index.revertEncodingToPending(capture: pendingCapture)

        let failCapture = try index.beginEncoding(
            photo: photos[4], vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: UUID()
        )
        _ = try index.commitFailed(capture: failCapture, reason: "boom")

        try commitValid(index: index, photo: foreign[0], space: space, catalogID: catalogID, vector: try vector(seed: 9))

        let corpus = try SemanticSearchCorpus.build(
            index: index,
            catalogInstanceID: catalogID,
            libraryID: library.id,
            vectorSpace: space,
            pageSize: 2
        )
        let context = SemanticTestSupport.serveContext(space: space, visibleLibraryIDs: visible)

        let allIDs = photos.map(\.id) + [9_999, foreign[0].id]
        let photoMap = Dictionary(uniqueKeysWithValues: (photos + foreign).map { ($0.id, $0) })

        for assetID in allIDs {
            let photo = photoMap[assetID]
            let served = try index.servedEmbeddingRecord(assetID: assetID, context: context, photoInCatalog: photo)
            let row = corpus.rowIndex(assetID: assetID)
            let fromCorpus: SemanticIndex.ServedEmbeddingRecord?
            if let row {
                fromCorpus = try corpus.servedRecord(atRow: row, photo: photo, context: context, space: space)
            } else {
                fromCorpus = nil
            }
            XCTAssertEqual(served?.vector, fromCorpus?.vector, "asset \(assetID)")
            XCTAssertEqual(served?.sourceBinding, fromCorpus?.sourceBinding, "binding \(assetID)")
        }
    }

    func testInvalidationTokenChangesWithEpoch() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        _ = try store.insertPhotos(1, inLibrary: library.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let before = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: space.id)
        try index.markAllStale(vectorSpaceID: space.id)
        let after = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: space.id)
        XCTAssertNotEqual(before.encodingEpoch, after.encodingEpoch)
    }

    func testTooLargeRefusesCorpus() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(3, inLibrary: library.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        for (offset, photo) in photos.enumerated() {
            try commitValid(
                index: index, photo: photo, space: space, catalogID: catalogID,
                vector: try vector(seed: UInt8(offset))
            )
        }
        XCTAssertThrowsError(
            try SemanticSearchCorpus.build(
                index: index,
                catalogInstanceID: catalogID,
                libraryID: library.id,
                vectorSpace: space,
                rowLimit: 2
            )
        ) { error in
            XCTAssertEqual(error as? SemanticSearchCorpusError, .tooLarge(count: 3))
        }
    }

    private func commitValid(
        index: SemanticIndex,
        photo: Photo,
        space: SemanticVectorSpace,
        catalogID: UUID,
        vector: Data
    ) throws {
        let capture = try index.beginEncoding(
            photo: photo, vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: UUID()
        )
        _ = try index.commitValid(
            capture: capture,
            vector: vector,
            expectedVectorByteCount: space.vectorByteLength,
            currentPhoto: photo,
            isCancelled: false
        )
    }

    private func vector(seed: UInt8) throws -> Data {
        try SemanticTestSupport.mockValidVector(space: .testMockV1, seed: seed)
    }
}