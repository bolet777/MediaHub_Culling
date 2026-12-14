import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class ContentRankingTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
    }

    func testRankingRespectsEligibleSubsetAndCut() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(5, inLibrary: library.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        let vectors: [[Float]] = try (0..<5).map { seed in
            try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: UInt8(seed + 10))))
        }
        for (photo, vectorData) in zip(photos, vectors) {
            let data = try SemanticVectorFP16.encodeL2Unit(vectorData, dimension: space.dimension)
            try commit(index: index, photo: photo, space: space, catalogID: catalogID, data: data)
        }
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let entries = photos.prefix(3).map {
            BrowseEntry(identity: $0.id, kind: .single, memberIDs: [$0.id])
        }
        let filteredOut = photos[4]
        let query = vectors[0]
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (ranked, coverage) = try ContentRanking.rank(
            entries: Array(entries),
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertFalse(ranked.contains(where: { $0.entryIdentity == filteredOut.id }))
        XCTAssertEqual(coverage.entriesInView, 3)
        XCTAssertEqual(coverage.shown, min(3, SearchCut.limit))
        XCTAssertTrue(coverage.satisfiesInvariant)
    }

    func testLessThanTwoHundredEligibleShown() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(10, inLibrary: library.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        for photo in photos {
            try commit(index: index, photo: photo, space: space, catalogID: catalogID, seed: UInt8(photo.id % 250))
        }
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let entries = photos.map { BrowseEntry(identity: $0.id, kind: .single, memberIDs: [$0.id]) }
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 1)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (ranked, coverage) = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(ranked.count, 10)
        XCTAssertEqual(coverage.shown, 10)
        XCTAssertEqual(Set(ranked.map(\.rank)), Set(1...10))
    }

    func testDefaultCutRemainsTwoHundredAndInjectedSimilarPhotoCutIsThirty() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(205, inLibrary: library.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        for (offset, photo) in photos.enumerated() {
            try commit(
                index: index,
                photo: photo,
                space: space,
                catalogID: catalogID,
                seed: UInt8(offset % 250)
            )
        }
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let entries = photos.map { BrowseEntry(identity: $0.id, kind: .single, memberIDs: [$0.id]) }
        let photosByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        let query = try Array(
            SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 17))
        )
        let context = SemanticTestSupport.serveContext(space: space, library: library)

        let content = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: photosByID,
            pairs: [],
            queryVector: query,
            context: context,
            space: space
        )
        let similar = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: photosByID,
            pairs: [],
            queryVector: query,
            context: context,
            space: space,
            limit: SimilarPhotoSearchCut.limit
        )

        XCTAssertEqual(SearchCut.limit, 200)
        XCTAssertEqual(content.ranked.count, 200)
        XCTAssertEqual(content.coverage.shown, 200)
        XCTAssertEqual(SimilarPhotoSearchCut.limit, 30)
        XCTAssertEqual(similar.ranked.count, 30)
        XCTAssertEqual(similar.coverage.shown, 30)
        XCTAssertEqual(
            similar.ranked.map(\.entryIdentity),
            Array(content.ranked.prefix(30)).map(\.entryIdentity),
            "la limite injectée ne change pas l’ordre exact"
        )
        XCTAssertEqual(similar.ranked.map(\.rank), Array(1...30))
    }

    private func commit(
        index: SemanticIndex,
        photo: Photo,
        space: SemanticVectorSpace,
        catalogID: UUID,
        data: Data? = nil,
        seed: UInt8 = 1
    ) throws {
        let vectorData = try data ?? SemanticTestSupport.mockValidVector(space: space, seed: seed)
        let capture = try index.beginEncoding(
            photo: photo, vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: UUID()
        )
        _ = try index.commitValid(
            capture: capture, vector: vectorData, expectedVectorByteCount: space.vectorByteLength,
            currentPhoto: photo, isCancelled: false
        )
    }
}