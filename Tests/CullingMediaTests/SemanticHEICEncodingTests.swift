import CullingCore
import CullingMedia
import CullingTestSupport
import CoreGraphics
import Foundation
import ImageIO
import XCTest

/// Slice 042 — HEIC/HEIF dans l’encodage sémantique (doubles uniquement).
final class SemanticHEICEncodingTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testAdmitsHEICAndHEIFCaseInsensitive() {
        XCTAssertTrue(SemanticImageEncodingFormats.admits(extension: "heic"))
        XCTAssertTrue(SemanticImageEncodingFormats.admits(extension: "HEIF"))
        XCTAssertTrue(SemanticImageEncodingFormats.admits(extension: "Jpg"))
        XCTAssertFalse(SemanticImageEncodingFormats.admits(extension: "dng"))
    }

    func testSyntheticHEICIsEncoded() async throws {
        try XCTSkipUnless(HEICIndicatorFixtures.encoderAvailable(), "Encodeur public.heic indisponible dans cet environnement")
        let root = try makeHEICFile(name: "sample.heic")
        let (library, libraryRoot) = try registerPhoto(at: root, ext: "heic")
        let photo = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first)

        let validating = PreprocessorValidatingEncoder()
        _ = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: libraryRoot,
            vectorSpace: .testMockV1,
            encoder: validating,
            assetIDs: [photo.id],
            progress: { _, _ in }
        )
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let row = try XCTUnwrap(try index.storedEmbedding(assetID: photo.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id))
        XCTAssertEqual(row.state, .valid)
    }

    func testFormerUnsupportedHEICIsReencodedWithoutClearingIndex() async throws {
        try XCTSkipUnless(HEICIndicatorFixtures.encoderAvailable(), "Encodeur public.heic indisponible")
        let root = try makeHEICFile(name: "retry.heic")
        let (library, libraryRoot) = try registerPhoto(at: root, ext: "heic")
        let photo = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .testMockV1)
        try index.markUnsupported(
            photo: photo,
            vectorSpaceID: SemanticVectorSpace.testMockV1.id,
            reason: "encoder-refuses-heic"
        )

        _ = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: libraryRoot,
            vectorSpace: .testMockV1,
            encoder: PreprocessorValidatingEncoder(),
            assetIDs: [photo.id],
            progress: { _, _ in }
        )
        let row = try XCTUnwrap(try index.storedEmbedding(assetID: photo.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id))
        XCTAssertEqual(row.state, .valid)
        XCTAssertNil(row.failureReason)
    }

    func testCorruptHEICRecordsFailedWithoutStoppingBatch() async throws {
        let folder = store.directory.appendingPathComponent("corrupt-heic", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let badURL = folder.appendingPathComponent("bad.heic")
        try Data([0, 1, 2, 3]).write(to: badURL)
        let goodURL = folder.appendingPathComponent("good.jpg")
        try writeMinimalJPEG(to: goodURL)

        let library = try store.catalog.addOrUpdateLibrary(
            path: folder.deletingLastPathComponent().path, name: "Lib", bookmark: Data([1]), volumeUUID: nil
        )
        let modified = Date(timeIntervalSince1970: 1_700_000_000)
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(relativePath: "corrupt-heic/bad.heic", fileExtension: "heic", byteSize: 4, modifiedAt: modified, state: .present),
            DiscoveredPhoto(relativePath: "corrupt-heic/good.jpg", fileExtension: "jpg", byteSize: 4, modifiedAt: modified, state: .present),
        ], inLibrary: library.id)
        let photos = try store.catalog.photos(inLibrary: library.id)
        let heic = try XCTUnwrap(photos.first { $0.fileExtension == "heic" })
        let jpg = try XCTUnwrap(photos.first { $0.fileExtension == "jpg" })

        let outcome = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: folder.deletingLastPathComponent(),
            vectorSpace: .testMockV1,
            encoder: PreprocessorValidatingEncoder(),
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        guard case let .completed(encoded, _) = outcome else {
            return XCTFail("expected completed, got \(outcome)")
        }
        XCTAssertEqual(encoded, 1)
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        XCTAssertEqual(try index.storedEmbedding(assetID: heic.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)?.state, .failed)
        XCTAssertEqual(try index.storedEmbedding(assetID: jpg.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)?.state, .valid)
    }

    func testDNGBesideHEICIsNotGroupedAndOnlyHEICEncoded() async throws {
        try XCTSkipUnless(HEICIndicatorFixtures.encoderAvailable(), "Encodeur public.heic indisponible")
        let folder = store.directory.appendingPathComponent("dng-heic", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let heicURL = folder.appendingPathComponent("shot.heic")
        XCTAssertNotNil(HEICIndicatorFixtures.write(to: heicURL, type: "public.heic"))
        let dngURL = folder.appendingPathComponent("shot.dng")
        try Data("dng".utf8).write(to: dngURL)

        let library = try store.catalog.addOrUpdateLibrary(
            path: folder.deletingLastPathComponent().path, name: "PairHEIC", bookmark: Data([3]), volumeUUID: nil
        )
        let modified = Date(timeIntervalSince1970: 1_700_000_000)
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(relativePath: "dng-heic/shot.heic", fileExtension: "heic", byteSize: 400, modifiedAt: modified, state: .present),
            DiscoveredPhoto(relativePath: "dng-heic/shot.dng", fileExtension: "dng", byteSize: 3, modifiedAt: modified, state: .present),
        ], inLibrary: library.id)
        try store.catalog.syncCapturePairs(inLibrary: library.id)
        let photos = try store.catalog.photos(inLibrary: library.id)
        let pairs = try store.catalog.capturePairs(inLibrary: library.id)
        XCTAssertTrue(pairs.isEmpty, "DNG+HEIC ne doit pas former de couple 039")
        XCTAssertEqual(SemanticAnalysisUnitResolver.encodingPhotoIDs(orderedPhotos: photos, pairs: pairs).count, 2)

        let counting = CountingSemanticImageEncoder()
        _ = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: folder.deletingLastPathComponent(),
            vectorSpace: .testMockV1,
            encoder: counting,
            assetIDs: photos.map(\.id),
            progress: { _, _ in }
        )
        XCTAssertEqual(counting.callCount, 1)
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let heic = try XCTUnwrap(photos.first { $0.fileExtension == "heic" })
        let dng = try XCTUnwrap(photos.first { $0.fileExtension == "dng" })
        XCTAssertEqual(try index.storedEmbedding(assetID: heic.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)?.state, .valid)
        XCTAssertEqual(
            try index.storedEmbedding(assetID: dng.id, vectorSpaceID: SemanticVectorSpace.testMockV1.id)?.state,
            .unsupported
        )
    }

    func testMixedLibraryCoverageCountsUnsupportedOnlyForRefusedFormats() throws {
        let space = SemanticVectorSpace.testMockV1
        let library = try store.addLibrary()
        let entries: [(String, String)] = [
            ("a.jpg", "jpg"), ("b.heic", "heic"), ("c.dng", "dng"), ("d.tif", "tif"),
        ]
        var photos: [Photo] = []
        for (path, ext) in entries {
            try store.catalog.upsertPhotos([
                DiscoveredPhoto(
                    relativePath: path, fileExtension: ext, byteSize: 10,
                    modifiedAt: Date(timeIntervalSince1970: 1), state: .present
                ),
            ], inLibrary: library.id)
        }
        photos = try store.catalog.photos(inLibrary: library.id)
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let catalogID = try store.catalog.catalogInstanceID()
        let jpeg = try XCTUnwrap(photos.first { $0.fileExtension == "jpg" })
        let heic = try XCTUnwrap(photos.first { $0.fileExtension == "heic" })
        try commitValid(index: index, photo: jpeg, space: space, catalogID: catalogID, seed: 1)
        try commitValid(index: index, photo: heic, space: space, catalogID: catalogID, seed: 2)
        for unsupported in photos.filter({ !SemanticImageEncodingFormats.admits(extension: $0.fileExtension) }) {
            try index.markUnsupported(
                photo: unsupported,
                vectorSpaceID: space.id,
                reason: SemanticImageEncodingFormats.unsupportedReason(forExtension: unsupported.fileExtension)
            )
        }

        let publication = BrowsePublication.entries(orderedPhotos: photos, pairs: [])
        let corpus = try SemanticSearchCorpus.build(
            index: index, catalogInstanceID: catalogID, libraryID: library.id, vectorSpace: space
        )
        let query = try Array(SemanticVectorFP16.decodeFloat32(try SemanticTestSupport.mockValidVector(seed: 1)))
        let context = SemanticTestSupport.serveContext(space: space, library: library)
        let (_, coverage) = try ContentRanking.rank(
            entries: publication,
            corpus: corpus,
            index: index,
            photosByID: Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) }),
            pairs: [],
            queryVector: query,
            context: context,
            space: space
        )
        XCTAssertEqual(coverage.eligible, 2)
        XCTAssertEqual(coverage.ineligible[.unsupported], 2)
        XCTAssertTrue(coverage.satisfiesInvariant)
    }

    func testHEICWithAlphaAndDisplayP3PreprocessorSucceeds() throws {
        try XCTSkipUnless(HEICIndicatorFixtures.encoderAvailable(), "Encodeur public.heic indisponible")
        let url = store.directory.appendingPathComponent("alpha-p3.heic")
        guard let p3 = CGColorSpace(name: CGColorSpace.displayP3),
              let image = makeRGBAImage(width: 16, height: 12, space: p3, alpha: true)
        else {
            throw XCTSkip("impossible de créer l’image Display P3")
        }
        guard writeHEIC(image: image, to: url) else {
            throw XCTSkip("écriture HEIC refusée")
        }
        XCTAssertNoThrow(try MSigLIPImagePreprocessor().pixelValuesNCHW(fileURL: url))
    }

    // MARK: - Helpers

    private func makeHEICFile(name: String) throws -> URL {
        let dir = store.directory.appendingPathComponent("heic-root", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        guard HEICIndicatorFixtures.write(to: url, type: "public.heic") != nil else {
            throw XCTSkip("Encodeur public.heic indisponible")
        }
        return url
    }

    private func registerPhoto(at fileURL: URL, ext: String) throws -> (Bibliotheque, URL) {
        let libraryRoot = fileURL.deletingLastPathComponent().deletingLastPathComponent()
        let library = try store.catalog.addOrUpdateLibrary(
            path: libraryRoot.path, name: "HEIC", bookmark: Data([9]), volumeUUID: nil
        )
        let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let modified = (attrs[.modificationDate] as? Date) ?? Date()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "heic-root/\(fileURL.lastPathComponent)",
                fileExtension: ext,
                byteSize: size,
                modifiedAt: modified,
                state: .present
            ),
        ], inLibrary: library.id)
        return (library, libraryRoot)
    }

    private func commitValid(
        index: SemanticIndex,
        photo: Photo,
        space: SemanticVectorSpace,
        catalogID: UUID,
        seed: UInt8
    ) throws {
        let binding = SemanticSourceBinding.from(photo: photo)
        let capture = try index.beginEncoding(
            photo: photo, vectorSpaceID: space.id, catalogInstanceID: catalogID, encodingSessionID: UUID()
        )
        let vector = try DeterministicSemanticImageEncoder(space: space).encode(
            photo: photo,
            sourceFileURL: URL(fileURLWithPath: "/dev/null"),
            fingerprint: binding.fingerprint
        )
        _ = try index.commitValid(
            capture: capture, vector: vector, expectedVectorByteCount: space.vectorByteLength,
            currentPhoto: photo, isCancelled: false
        )
    }

    private func makeRGBAImage(width: Int, height: Int, space: CGColorSpace, alpha: Bool) -> CGImage? {
        let info: CGBitmapInfo = alpha
            ? CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
            : CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: info.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: alpha ? 0.7 : 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    private func writeMinimalJPEG(to url: URL) throws {
        guard let image = makeRGBAImage(width: 8, height: 8, space: CGColorSpaceCreateDeviceRGB(), alpha: false),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)
        else {
            throw XCTSkip("impossible d’écrire un JPEG synthétique")
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw XCTSkip("finalisation JPEG refusée")
        }
    }

    private func writeHEIC(image: CGImage, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
}

/// Encodeur de test : refuse les fichiers illisibles par ImageIO, sinon vecteur déterministe.
private struct PreprocessorValidatingEncoder: SemanticImageEncoding {
    let space: SemanticVectorSpace
    var isSimulated: Bool { space.isSimulated }
    private let inner: DeterministicSemanticImageEncoder
    private let preprocessor = MSigLIPImagePreprocessor()

    init(space: SemanticVectorSpace = .testMockV1) {
        self.space = space
        self.inner = DeterministicSemanticImageEncoder(space: space)
    }

    func encode(photo: Photo, sourceFileURL: URL, fingerprint: SemanticSourceFingerprint) throws -> Data {
        _ = try preprocessor.pixelValuesNCHW(fileURL: sourceFileURL)
        return try inner.encode(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
    }
}