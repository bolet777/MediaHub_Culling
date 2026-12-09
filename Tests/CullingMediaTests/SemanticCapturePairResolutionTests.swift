import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticCapturePairResolutionTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testGroupedPairIndexesJPEGOnly() async throws {
        let root = store.directory.appendingPathComponent("pair-root", isDirectory: true)
        let folder = root.appendingPathComponent("p", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let jpegURL = folder.appendingPathComponent("shot.jpg")
        let dngURL = folder.appendingPathComponent("shot.dng")
        try Data("jpeg-body".utf8).write(to: jpegURL)
        try Data("dng-body".utf8).write(to: dngURL)
        let library = try store.catalog.addOrUpdateLibrary(
            path: root.path, name: "Pair", bookmark: Data([2]), volumeUUID: nil
        )
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/shot.jpg", fileExtension: "jpg",
                byteSize: 9, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            ),
            DiscoveredPhoto(
                relativePath: "p/shot.dng", fileExtension: "dng",
                byteSize: 8, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
            ),
        ], inLibrary: library.id)
        try store.catalog.syncCapturePairs(inLibrary: library.id)
        let photos = try store.catalog.photos(inLibrary: library.id)
        let pairs = try store.catalog.capturePairs(inLibrary: library.id)
        XCTAssertFalse(pairs.isEmpty)
        let unitIDs = SemanticAnalysisUnitResolver.encodingPhotoIDs(orderedPhotos: photos, pairs: pairs)
        XCTAssertEqual(unitIDs.count, 1)
        let jpeg = try XCTUnwrap(photos.first { $0.fileExtension == "jpg" })
        XCTAssertEqual(unitIDs, [jpeg.id])

        let counting = CountingSemanticImageEncoder()
        _ = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: root,
            vectorSpace: .testMockV1,
            encoder: counting,
            assetIDs: unitIDs,
            progress: { _, _ in }
        )
        XCTAssertEqual(counting.callCount, 1)
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let dng = try XCTUnwrap(photos.first { $0.fileExtension == "dng" })
        XCTAssertNil(try index.storedEmbedding(assetID: dng.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)?.vector)
    }

    func testSeparatedPairAllowsBothMembers() async throws {
        let library = try store.addLibrary()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/a.jpg", fileExtension: "jpg",
                byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 1), state: .present
            ),
            DiscoveredPhoto(
                relativePath: "p/a.dng", fileExtension: "dng",
                byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 1), state: .present
            ),
        ], inLibrary: library.id)
        try store.catalog.syncCapturePairs(inLibrary: library.id)
        _ = try store.catalog.setCapturePairSeparated(true, libraryID: library.id, folderKey: "p", stemKey: "a")
        let photos = try store.catalog.photos(inLibrary: library.id)
        let pairs = try store.catalog.capturePairs(inLibrary: library.id)
        let unitIDs = SemanticAnalysisUnitResolver.encodingPhotoIDs(orderedPhotos: photos, pairs: pairs)
        XCTAssertEqual(unitIDs.count, 2)
    }

    func testDNGExtensionMarkedUnsupportedWhenIndexedAlone() async throws {
        let library = try store.addLibrary()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/lone.dng", fileExtension: "dng",
                byteSize: 3, modifiedAt: Date(timeIntervalSince1970: 1), state: .present
            ),
        ], inLibrary: library.id)
        let photo = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first)
        _ = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: store.indexerRoot(for: library),
            vectorSpace: .testMockV1,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: [photo.id],
            progress: { _, _ in }
        )
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let row = try index.storedEmbedding(assetID: photo.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)
        XCTAssertEqual(row?.state, .unsupported)
        XCTAssertEqual(row?.failureReason, "encoder-refuses-dng")
    }
}