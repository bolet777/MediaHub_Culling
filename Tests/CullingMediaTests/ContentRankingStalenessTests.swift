import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class ContentRankingStalenessTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
    }

    func testStaleBindingAfterFileReplacement() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        var photos = try store.insertPhotos(1, inLibrary: library.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        try commit(index: index, photo: photos[0], space: space, catalogID: catalogID, seed: 11)
        try store.catalog.upsertPhotos(
            [DiscoveredPhoto(
                relativePath: photos[0].relativePath,
                fileExtension: photos[0].fileExtension,
                byteSize: photos[0].byteSize + 10,
                modifiedAt: photos[0].modifiedAt,
                state: photos[0].state
            )],
            inLibrary: library.id
        )
        let refreshed = try store.catalog.photos(inLibrary: library.id)
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let entry = BrowseEntry(identity: refreshed[0].id, kind: .single, memberIDs: [refreshed[0].id])
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 11)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (_, coverage) = try ContentRanking.rank(
            entries: [entry],
            corpus: corpus,
            index: index,
            photosByID: [refreshed[0].id: refreshed[0]],
            pairs: [],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(coverage.ineligible[.stale], 1)
        XCTAssertEqual(coverage.eligible, 0)
    }

    func testHiddenLibraryNotEligible() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        try commit(index: index, photo: photos[0], space: space, catalogID: catalogID, seed: 3)
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let entry = BrowseEntry(identity: photos[0].id, kind: .single, memberIDs: [photos[0].id])
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 3)))
        let context = SemanticEmbeddingServeContext(activeVectorSpaceID: space.id, visibleLibraryIDs: [])
        let (_, coverage) = try ContentRanking.rank(
            entries: [entry],
            corpus: corpus,
            index: index,
            photosByID: [photos[0].id: photos[0]],
            pairs: [],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(coverage.ineligible[.hiddenLibrary], 1)
    }

    func testMissingPhotoCounted() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let corpus = try SemanticSearchCorpus.build(
            index: index,
            catalogInstanceID: try store.catalog.catalogInstanceID(),
            libraryID: library.id,
            vectorSpace: space
        )
        let entry = BrowseEntry(identity: 42, kind: .single, memberIDs: [42])
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 1)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (_, coverage) = try ContentRanking.rank(
            entries: [entry],
            corpus: corpus,
            index: index,
            photosByID: [:],
            pairs: [],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(coverage.ineligible[.missingPhoto], 1)
    }

    private func commit(
        index: SemanticIndex,
        photo: Photo,
        space: SemanticVectorSpace,
        catalogID: UUID,
        seed: UInt8
    ) throws {
        let data = try SemanticTestSupport.mockValidVector(space: space, seed: seed)
        let capture = try index.beginEncoding(
            photo: photo, vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: UUID()
        )
        _ = try index.commitValid(
            capture: capture, vector: data, expectedVectorByteCount: space.vectorByteLength,
            currentPhoto: photo, isCancelled: false
        )
    }
}