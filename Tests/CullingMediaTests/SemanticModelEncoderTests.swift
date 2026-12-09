import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticModelEncoderTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testVectorSpaceRegisterRefusesMetadataDrift() throws {
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .testMockV1)
        var drifted = SemanticVectorSpace.testMockV1
        drifted.dimension = 512
        XCTAssertThrowsError(try index.register(vectorSpace: drifted)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .vectorSpaceMetadataMismatch)
        }
    }

    func testMockEncoderCannotIndexRealSpace() async throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        var indexer = SemanticIndexer()
        indexer.testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 1, minBackoffSeconds: 0)
        let outcome = await indexer.run(
            catalog: store.catalog,
            library: library,
            libraryRoot: store.indexerRoot(for: library),
            vectorSpace: .msiglipImageFP16V1,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        guard case .indexFailed(_, let message) = outcome else {
            return XCTFail("expected indexFailed")
        }
        XCTAssertTrue(message.contains("simulation mismatch") || message.contains("space mismatch"))
    }

    func testUnsupportedFormatMarkedStable() async throws {
        let library = try store.addLibrary()
        try store.catalog.upsertPhotos(
            [DiscoveredPhoto(
                relativePath: "p/sample.heic",
                fileExtension: "heic",
                byteSize: 12,
                modifiedAt: Date(timeIntervalSince1970: 1_700_000_000),
                state: .present
            )],
            inLibrary: library.id
        )
        let photos = try store.catalog.photos(inLibrary: library.id)
        var indexer = SemanticIndexer()
        indexer.testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 1, minBackoffSeconds: 0)
        _ = await indexer.run(
            catalog: store.catalog,
            library: library,
            libraryRoot: store.indexerRoot(for: library),
            vectorSpace: .testMockV1,
            encoder: DeterministicSemanticImageEncoder(),
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let row = try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)
        XCTAssertEqual(row?.state, .unsupported)
    }

    func testRetryAfterFailureWithZeroBackoff() async throws {
        let disk = try store.addOnDiskLibrary(photoCount: 1)
        let photos = try store.catalog.photos(inLibrary: disk.library.id)
        let hashesBefore = try store.sha256Fingerprints(of: disk.fileURLs)
        let encoder = FailingSemanticImageEncoder()
        encoder.failAssetIDs = [photos[0].id]
        var indexer = SemanticIndexer()
        indexer.testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 3, minBackoffSeconds: 0)
        _ = await indexer.run(
            catalog: store.catalog,
            library: disk.library,
            libraryRoot: disk.root,
            vectorSpace: .testMockV1,
            encoder: encoder,
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        let mid = try SemanticIndex.openOrCreate(catalog: store.catalog)
        XCTAssertEqual(try mid.storedEmbedding(assetID: photos[0].id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)?.state, .failed)

        encoder.failAssetIDs = []
        _ = await indexer.run(
            catalog: store.catalog,
            library: disk.library,
            libraryRoot: disk.root,
            vectorSpace: .testMockV1,
            encoder: encoder,
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let space = SemanticVectorSpace.testMockV1
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: photos[0].id,
            context: SemanticTestSupport.serveContext(space: space, library: disk.library),
            photoInCatalog: photos[0]
        ))
        XCTAssertEqual(try store.sha256Fingerprints(of: disk.fileURLs), hashesBefore)
    }

    func testBundleManifestRejectsTamperedArtifact() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-bundle-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let manifestSrc = SemanticFixturePaths.bundleManifestURL
        try FileManager.default.copyItem(at: manifestSrc, to: root.appendingPathComponent("msiglip-image-fp16-bundle-manifest.json"))
        let modelDir = root.appendingPathComponent("image-fp16.mlmodelc/weights", isDirectory: true)
        try FileManager.default.createDirectory(at: modelDir, withIntermediateDirectories: true)
        try Data([0x00]).write(to: modelDir.appendingPathComponent("weight.bin"))
        try Data([0x01]).write(to: root.appendingPathComponent("image-fp16.mlmodelc/coremldata.bin"))
        XCTAssertThrowsError(try SemanticModelBundle.load(from: root, expectedSpace: .msiglipImageFP16V1))
    }

    func testInvalidVectorRejectedOnCommit() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let capture = try index.beginEncoding(
            photo: photos[0],
            vectorSpaceID: space.id,
            catalogInstanceID: try store.catalog.catalogInstanceID(),
            encodingSessionID: UUID()
        )
        let bad = Data(repeating: 0xff, count: space.vectorByteLength)
        let outcome = try index.commitValid(
            capture: capture,
            vector: bad,
            expectedVectorByteCount: space.vectorByteLength,
            currentPhoto: photos[0],
            isCancelled: false
        )
        XCTAssertEqual(outcome, .vectorRejected)
    }
}