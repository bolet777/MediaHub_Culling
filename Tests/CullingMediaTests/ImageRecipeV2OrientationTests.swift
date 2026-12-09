import CoreGraphics
import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import ImageIO
import XCTest

/// Invariance EXIF de la recette v2. Mutation M-b : ne pas appliquer l’orientation
/// doit faire échouer `testSyntheticEXIFOrientationInvarianceMeetsThreshold`.
final class ImageRecipeV2OrientationTests: XCTestCase {
    private let preprocessor = MSigLIPImagePreprocessorV2()

    func testProductionRecipeIsV2NotTheHistoricalPillowPath() {
        XCTAssertEqual(MSigLIPImagePreprocessorV2.recipeID, SemanticVectorSpace.msiglipImageFP16V2.preprocessRecipe)
        XCTAssertEqual(MSigLIPImagePreprocessorV2.thumbnailMaxPixelSize, 512)
        XCTAssertNotEqual(MSigLIPImagePreprocessorV2.recipeID, SemanticVectorSpace.msiglipImageFP16V1.preprocessRecipe)
    }

    func testSyntheticEXIFOrientationInvarianceMeetsThreshold() throws {
        let upright = try pattern(width: 800, height: 500)
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = root.appendingPathComponent("o1.png")
        try ViewerFixtures.write(upright, to: original, type: "public.png", orientation: 1, quality: 1)
        let base = try preprocessor.pixelValuesNCHW(fileURL: original)
        var cosines: [Double] = []
        for tag in [3, 6, 8] {
            let stored = try ViewerFixtures.storedImage(for: upright, orientation: tag)
            let copy = root.appendingPathComponent("o\(tag).png")
            try ViewerFixtures.write(stored, to: copy, type: "public.png", orientation: tag, quality: 1)
            let vector = try preprocessor.pixelValuesNCHW(fileURL: copy)
            cosines.append(cosine(base, vector))
        }
        let sorted = cosines.sorted()
        let median = sorted[sorted.count / 2]
        let minimum = sorted[0]
        XCTAssertGreaterThanOrEqual(median, 0.995, "médiane \(median) cosinus \(cosines)")
        XCTAssertGreaterThanOrEqual(minimum, 0.97, "minimum \(minimum) cosinus \(cosines)")
    }

    func testOrientation1GoldenMatchesHistoricalRecipeOnSmallFixture() throws {
        let upright = try pattern(width: 200, height: 120)
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("small.png")
        try ViewerFixtures.write(upright, to: url, type: "public.png", orientation: 1, quality: 1)
        let v2 = try preprocessor.pixelValuesNCHW(fileURL: url)
        let v1 = try MSigLIPImagePreprocessor().pixelValuesNCHW(fileURL: url)
        let value = cosine(v1, v2)
        XCTAssertGreaterThanOrEqual(value, 0.995, "cosinus tenseur v1/v2 \(value)")
        XCTAssertLessThan(value, 1.000_000_1)
    }

    func testJPEGHEICAndPNGAreAdmitted() throws {
        let upright = try pattern(width: 160, height: 90)
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let jpeg = root.appendingPathComponent("a.jpg")
        let png = root.appendingPathComponent("a.png")
        try ViewerFixtures.write(upright, to: jpeg, type: "public.jpeg", orientation: 1, quality: 0.95)
        try ViewerFixtures.write(upright, to: png, type: "public.png", orientation: 1, quality: 1)
        let expected = 3 * MSigLIPImagePreprocessor.edgeSize * MSigLIPImagePreprocessor.edgeSize
        XCTAssertEqual(try preprocessor.pixelValuesNCHW(fileURL: jpeg).count, expected)
        XCTAssertEqual(try preprocessor.pixelValuesNCHW(fileURL: png).count, expected)
        let heic = root.appendingPathComponent("a.heic")
        guard writeHEIC(upright, to: heic) else {
            throw XCTSkip("Encodeur public.heic indisponible")
        }
        XCTAssertEqual(try preprocessor.pixelValuesNCHW(fileURL: heic).count, expected)
    }

    func testMissingEXIFMatchesOrientation1() throws {
        let upright = try pattern(width: 180, height: 100)
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let tagged = root.appendingPathComponent("tagged.png")
        let bare = root.appendingPathComponent("bare.png")
        try ViewerFixtures.write(upright, to: tagged, type: "public.png", orientation: 1, quality: 1)
        try ViewerFixtures.write(upright, to: bare, type: "public.png", orientation: nil, quality: 1)
        let value = cosine(
            try preprocessor.pixelValuesNCHW(fileURL: tagged),
            try preprocessor.pixelValuesNCHW(fileURL: bare)
        )
        XCTAssertGreaterThanOrEqual(value, 0.995, "sans EXIF \(value)")
    }

    func testInvalidOrientationIsTreatedAsUpright() throws {
        let upright = try pattern(width: 180, height: 100)
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let tagged = root.appendingPathComponent("o1.png")
        let invalid = root.appendingPathComponent("o9.png")
        try ViewerFixtures.write(upright, to: tagged, type: "public.png", orientation: 1, quality: 1)
        try ViewerFixtures.write(upright, to: invalid, type: "public.png", orientation: 9, quality: 1)
        let value = cosine(
            try preprocessor.pixelValuesNCHW(fileURL: tagged),
            try preprocessor.pixelValuesNCHW(fileURL: invalid)
        )
        XCTAssertGreaterThanOrEqual(value, 0.995, "orientation 9 \(value)")
    }

    func testCorruptFileFailsWithoutStoppingTheBatch() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let upright = try pattern(width: 64, height: 40)
        try ViewerFixtures.write(upright, to: root.appendingPathComponent("ok.png"), type: "public.png")
        try Data([0x00, 0x01, 0x02, 0x03]).write(to: root.appendingPathComponent("bad.jpg"))
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let now = Date()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "bad.jpg", fileExtension: "jpg",
                byteSize: 4, modifiedAt: now, state: .present
            ),
            DiscoveredPhoto(
                relativePath: "ok.png", fileExtension: "png",
                byteSize: 80, modifiedAt: now, state: .present
            ),
        ], inLibrary: library.id)
        let photos = try store.catalog.photos(inLibrary: library.id)
        let bad = try XCTUnwrap(photos.first { $0.relativePath == "bad.jpg" })
        let ok = try XCTUnwrap(photos.first { $0.relativePath == "ok.png" })
        let space = SemanticVectorSpace.msiglipImageFP16V2
        let outcome = await SemanticIndexer().run(
            catalog: store.catalog,
            library: library,
            libraryRoot: root,
            vectorSpace: space,
            encoder: RecipeV2ThenConstantEncoder(space: space),
            assetIDs: [bad.id, ok.id],
            progress: { _, _ in }
        )
        guard case .completed = outcome else {
            return XCTFail("le lot ne doit pas s’arrêter : \(outcome)")
        }
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        XCTAssertEqual(try index.storedEmbedding(assetID: bad.id, vectorSpaceID: space.id)?.state, .failed)
        XCTAssertEqual(try index.storedEmbedding(assetID: ok.id, vectorSpaceID: space.id)?.state, .valid)
    }

    private func makeRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("image-recipe-v2-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func pattern(width: Int, height: Int) throws -> CGImage {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw MSigLIPPreprocessorError.graphicsContext
        }
        ctx.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0.95, green: 0.2, blue: 0.1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width / 5, height: height / 3))
        ctx.setFillColor(CGColor(red: 0.1, green: 0.85, blue: 0.2, alpha: 1))
        ctx.fill(CGRect(x: width / 2, y: height / 2, width: width / 4, height: height / 5))
        guard let image = ctx.makeImage() else { throw MSigLIPPreprocessorError.sourceImage }
        return image
    }

    private func cosine(_ a: [Float], _ b: [Float]) -> Double {
        precondition(a.count == b.count)
        var dot = 0.0
        var na = 0.0
        var nb = 0.0
        for i in 0..<a.count {
            let x = Double(a[i])
            let y = Double(b[i])
            dot += x * y
            na += x * x
            nb += y * y
        }
        return dot / (sqrt(na) * sqrt(nb))
    }

    private func writeHEIC(_ image: CGImage, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
}

private struct RecipeV2ThenConstantEncoder: SemanticImageEncoding {
    let space: SemanticVectorSpace
    var isSimulated: Bool { false }
    private let preprocessor = MSigLIPImagePreprocessorV2()

    func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        _ = photo
        _ = fingerprint
        _ = try preprocessor.pixelValuesNCHW(fileURL: sourceFileURL)
        return try SemanticTestSupport.mockValidVector(space: space, seed: 0x21)
    }
}
