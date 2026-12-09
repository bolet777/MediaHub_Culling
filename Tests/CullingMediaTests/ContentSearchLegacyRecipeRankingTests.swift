import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class ContentSearchLegacyRecipeRankingTests: XCTestCase {
    func testLegacyV1CountsAsOldRecipeAndKeepsTheSum() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let v1 = SemanticVectorSpace.msiglipImageFP16V1
        let v2 = SemanticVectorSpace.msiglipImageFP16V2
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: v2)
        defer { try? index.shutDown() }
        try index.register(vectorSpace: v1)
        try index.storeValid(
            photo: photos[0],
            vectorSpaceID: v1.id,
            vector: try SemanticTestSupport.mockValidVector(space: v1, seed: 0x7)
        )
        try index.storeValid(
            photo: photos[1],
            vectorSpaceID: v2.id,
            vector: try SemanticTestSupport.mockValidVector(space: v2, seed: 0x8)
        )

        let corpus = SemanticSearchCorpus(
            catalogInstanceID: try store.catalog.catalogInstanceID(),
            vectorSpaceID: v2.id,
            libraryID: library.id,
            dimension: v2.dimension,
            rows: 1,
            assetIDs: [photos[1].id],
            bindings: [
                SemanticSourceBinding(
                    libraryId: library.id,
                    relativePath: photos[1].relativePath,
                    fingerprint: SemanticSourceFingerprint(
                        byteSize: photos[1].byteSize,
                        contentModificationTime: photos[1].modifiedAt.timeIntervalSince1970
                    )
                ),
            ],
            matrix: try SemanticTestSupport.mockValidVector(space: v2, seed: 0x8),
            token: try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: v2.id)
        )
        let entries = photos.map { BrowseEntry(identity: $0.id, kind: .single, memberIDs: [$0.id]) }
        let photosByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        let query = [Float](repeating: 0, count: v2.dimension)
        let result = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: photosByID,
            pairs: [],
            queryVector: query,
            context: SemanticTestSupport.serveContext(space: v2, library: library),
            space: v2
        )
        XCTAssertEqual(result.coverage.entriesInView, 2)
        XCTAssertEqual(result.coverage.eligible, 1)
        XCTAssertEqual(result.coverage.ineligible[.legacyRecipe], 1)
        XCTAssertTrue(result.coverage.satisfiesInvariant)
        XCTAssertEqual(result.ranked.map(\.entryIdentity), [photos[1].id])
        let servedV1 = try index.servedEmbedding(
            assetID: photos[0].id,
            context: SemanticTestSupport.serveContext(space: v2, library: library),
            photoInCatalog: photos[0]
        )
        XCTAssertNil(servedV1)
    }
}
