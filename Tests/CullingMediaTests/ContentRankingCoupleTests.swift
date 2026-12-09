import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class ContentRankingCoupleTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
    }

    func testGroupedCoupleUsesJPEGScore() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let jpeg = photos[0]
        let dng = photos[1]
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        try commit(index: index, photo: jpeg, space: space, catalogID: catalogID, seed: 20)

        let pair = StoredCapturePair(
            libraryID: library.id, folderKey: "f", stemKey: "s",
            jpegAssetID: jpeg.id, dngAssetID: dng.id, separated: false
        )
        let entries = BrowsePublication.entries(orderedPhotos: photos, pairs: [pair])
        XCTAssertEqual(entries.count, 1)

        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 20)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (ranked, coverage) = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [pair],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(ranked.count, 1)
        XCTAssertEqual(ranked[0].provenance, RankedEntry.Provenance.jpegOfCouple)
        XCTAssertEqual(coverage.eligible, 1)
        XCTAssertTrue(coverage.satisfiesInvariant)
    }

    func testSeparatedCoupleMarksDNGIneligible() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let jpeg = photos[0]
        let dng = photos[1]
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        try commit(index: index, photo: jpeg, space: space, catalogID: catalogID, seed: 40)

        let pair = StoredCapturePair(
            libraryID: library.id, folderKey: "f", stemKey: "s",
            jpegAssetID: jpeg.id, dngAssetID: dng.id, separated: true
        )
        let entries = BrowsePublication.entries(orderedPhotos: photos, pairs: [pair])
        XCTAssertEqual(entries.count, 2)

        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 40)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (ranked, coverage) = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [pair],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(ranked.count, 1)
        XCTAssertEqual(ranked[0].entryIdentity, jpeg.id)
        XCTAssertEqual(coverage.ineligible[.coupleMemberWithoutOwnVector], 1)
        XCTAssertTrue(coverage.satisfiesInvariant)
    }

    func testFilterKeepingOnlyDNGLeavesEntryUnranked() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let jpeg = photos[0]
        let dng = photos[1]
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        try commit(index: index, photo: jpeg, space: space, catalogID: catalogID, seed: 55)

        let pair = StoredCapturePair(
            libraryID: library.id, folderKey: "f", stemKey: "s",
            jpegAssetID: jpeg.id, dngAssetID: dng.id, separated: true
        )
        let dngOnly = BrowseEntry(identity: dng.id, kind: .single, memberIDs: [dng.id])
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 55)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (ranked, coverage) = try ContentRanking.rank(
            entries: [dngOnly],
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [pair],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertTrue(ranked.isEmpty)
        XCTAssertEqual(coverage.ineligible[.coupleMemberWithoutOwnVector], 1)
        XCTAssertTrue(coverage.satisfiesInvariant)
    }

    func testGroupedCoupleRanksWhenJPEGUnavailable() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        var photos = try store.insertPhotos(2, inLibrary: library.id)
        let jpeg = photos[0]
        let dng = photos[1]
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        try commit(index: index, photo: jpeg, space: space, catalogID: catalogID, seed: 66)
        photos[0] = Photo(
            id: jpeg.id, libraryId: jpeg.libraryId, relativePath: jpeg.relativePath,
            fileExtension: jpeg.fileExtension, byteSize: jpeg.byteSize, modifiedAt: jpeg.modifiedAt,
            state: .unavailable
        )
        let pair = StoredCapturePair(
            libraryID: library.id, folderKey: "f", stemKey: "s",
            jpegAssetID: jpeg.id, dngAssetID: dng.id, separated: false
        )
        let entries = BrowsePublication.entries(orderedPhotos: photos, pairs: [pair])
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 66)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (ranked, coverage) = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [pair],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(ranked.count, 1)
        XCTAssertEqual(ranked[0].provenance, .jpegOfCouple)
        XCTAssertEqual(coverage.eligible, 1)
        XCTAssertTrue(coverage.satisfiesInvariant)
    }

    func testSeparatedDNGNeverCopiesJPEGRank() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let jpeg = photos[0]
        let dng = photos[1]
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        try commit(index: index, photo: jpeg, space: space, catalogID: catalogID, seed: 80)
        let pair = StoredCapturePair(
            libraryID: library.id, folderKey: "f", stemKey: "s",
            jpegAssetID: jpeg.id, dngAssetID: dng.id, separated: true
        )
        let entries = BrowsePublication.entries(orderedPhotos: photos, pairs: [pair])
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 80)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (ranked, coverage) = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [pair],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(ranked.map(\.entryIdentity), [jpeg.id])
        XCTAssertFalse(ranked.contains(where: { $0.entryIdentity == dng.id }))
        XCTAssertEqual(coverage.ineligible[.coupleMemberWithoutOwnVector], 1)
    }

    func testJPEGNotIndexedMarksDNGCovered() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let jpeg = photos[0]
        let dng = photos[1]
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let pair = StoredCapturePair(
            libraryID: library.id, folderKey: "f", stemKey: "s",
            jpegAssetID: jpeg.id, dngAssetID: dng.id, separated: true
        )
        let entries = BrowsePublication.entries(orderedPhotos: photos, pairs: [pair])
        let corpus = try SemanticSearchCorpus.build(
            index: index,
            catalogInstanceID: try store.catalog.catalogInstanceID(),
            libraryID: library.id,
            vectorSpace: space
        )
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 1)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (_, coverage) = try ContentRanking.rank(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [pair],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(coverage.ineligible[.notIndexed], 1)
        XCTAssertEqual(coverage.ineligible[.coveredByJPEG], 1)
        XCTAssertTrue(coverage.satisfiesInvariant)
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