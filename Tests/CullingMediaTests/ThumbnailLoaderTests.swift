import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

final class ThumbnailLoaderTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var cache: URL!

    override func setUpWithError() throws {
        library = try TemporaryLibrary()
        cache = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("culling-thumbs-\(UUID().uuidString)")
    }

    override func tearDown() {
        library.remove()
        try? FileManager.default.removeItem(at: cache)
    }

    private func request(_ file: URL, name: String) -> ThumbnailRequest {
        ThumbnailRequest(libraryId: 1, relativePath: name, byteSize: 10,
                         modifiedAt: Date(timeIntervalSince1970: 1_000), fileURL: file)
    }

    func testThumbnailIsReducedCachedOnDiskAndNothingIsWrittenNextToThePhotos() async throws {
        let file = try library.addImage("big.jpg", width: 1200, height: 800)
        let before = try library.snapshot()
        let loader = ThumbnailLoader(cacheDirectory: cache, maxPixel: 512)
        let req = request(file, name: "big.jpg")

        let image = await loader.load(req)
        XCTAssertEqual(image.map { max($0.width, $0.height) }, 512)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: cache.path).count, 1)
        XCTAssertEqual(try library.snapshot(), before)

        // Une vignette en cache reste disponible quand le fichier a disparu
        // (photo indisponible) : nouveau chargeur, mémoire vide, original supprimé.
        try FileManager.default.removeItem(at: file)
        let fresh = ThumbnailLoader(cacheDirectory: cache, maxPixel: 512)
        let fromDisk = await fresh.load(req, allowDecoding: false)
        XCTAssertNotNil(fromDisk)
        let nothing = await fresh.load(request(file, name: "other.jpg"), allowDecoding: false)
        XCTAssertNil(nothing)
    }

    func testUnreadableFileGivesNoThumbnail() async throws {
        let file = try library.addFile("broken.jpg")
        let loader = ThumbnailLoader(cacheDirectory: cache)
        let image = await loader.load(request(file, name: "broken.jpg"))
        XCTAssertNil(image)
    }

    func testCacheKeyChangesWhenTheFileChanges() {
        let url = URL(fileURLWithPath: "/x")
        let a = ThumbnailRequest(libraryId: 1, relativePath: "a.jpg", byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 1), fileURL: url)
        let b = ThumbnailRequest(libraryId: 1, relativePath: "a.jpg", byteSize: 2, modifiedAt: Date(timeIntervalSince1970: 1), fileURL: url)
        let c = ThumbnailRequest(libraryId: 1, relativePath: "a.jpg", byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 2), fileURL: url)
        XCTAssertNotEqual(a.cacheKey(maxPixel: 512), b.cacheKey(maxPixel: 512))
        XCTAssertNotEqual(a.cacheKey(maxPixel: 512), c.cacheKey(maxPixel: 512))
    }
}
