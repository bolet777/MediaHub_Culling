import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

final class CapturePairRefreshTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var store: TestCatalog!

    override func setUpWithError() throws {
        library = try TemporaryLibrary()
        store = try TestCatalog()
    }

    override func tearDown() {
        library.remove()
        store.remove()
    }

    func testOnlyStructuralCandidatesAreOpenedAndAVetoClearsLinks() throws {
        let bibliotheque = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        try library.addImage("IMG_1001.jpg")
        try library.addFile("IMG_1001.dng")
        try library.addImage("seul.jpg")
        try store.catalog.upsertPhotos([
            photo("IMG_1001.jpg", "jpg"), photo("IMG_1001.dng", "dng"), photo("seul.jpg", "jpg"),
        ], inLibrary: bibliotheque.id)
        let reader = RecordingFacts()
        try CapturePairRefresh.refresh(
            catalog: store.catalog, libraryID: bibliotheque.id, root: library.root, reader: reader
        )
        XCTAssertEqual(Set(reader.opened), ["IMG_1001.jpg", "IMG_1001.dng"])
        let linked = try XCTUnwrap(store.catalog.capturePairs(inLibrary: bibliotheque.id).first)
        XCTAssertNotNil(linked.jpegAssetID)
        XCTAssertNotNil(linked.dngAssetID)

        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        let jpeg = try XCTUnwrap(photos.first { $0.fileExtension == "jpg" && $0.fileName.hasPrefix("IMG") })
        let dng = try XCTUnwrap(photos.first { $0.fileExtension == "dng" })
        try store.catalog.setRating(PhotoRating(2), forPhoto: jpeg.id)
        try store.catalog.setRating(PhotoRating(5), forPhoto: dng.id)
        try store.catalog.setCapturePairSeparated(
            true, libraryID: bibliotheque.id, folderKey: linked.folderKey, stemKey: linked.stemKey
        )
        reader.byName = [
            "IMG_1001.jpg": CaptureFacts(instant: CaptureInstantParser.parse("2020:01:02 03:04:05")),
            "IMG_1001.dng": CaptureFacts(instant: CaptureInstantParser.parse("2020:01:02 03:04:08")),
        ]
        try CapturePairRefresh.refresh(
            catalog: store.catalog, libraryID: bibliotheque.id, root: library.root, reader: reader
        )
        let cleared = try XCTUnwrap(store.catalog.capturePairs(inLibrary: bibliotheque.id).first)
        XCTAssertNil(cleared.jpegAssetID)
        XCTAssertNil(cleared.dngAssetID)
        XCTAssertTrue(cleared.separated)
        let ratings = try store.rawQuery("SELECT asset_id, stars FROM cull_rating ORDER BY asset_id")
        XCTAssertEqual(ratings, [[String(jpeg.id), "2"], [String(dng.id), "5"]])
    }

    func testAnEligibleRefreshKeepsSeparatedAndDoesNotCopyRatings() throws {
        let bibliotheque = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        try store.catalog.upsertPhotos([
            photo("a.jpg", "jpg"), photo("a.dng", "dng"),
        ], inLibrary: bibliotheque.id)
        try CapturePairRefresh.refresh(
            catalog: store.catalog, libraryID: bibliotheque.id, root: library.root, reader: RecordingFacts()
        )
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        let jpeg = try XCTUnwrap(photos.first { $0.fileExtension == "jpg" })
        let dng = try XCTUnwrap(photos.first { $0.fileExtension == "dng" })
        try store.catalog.setRating(PhotoRating(2), forPhoto: jpeg.id)
        try store.catalog.setRating(PhotoRating(5), forPhoto: dng.id)
        let pair = try XCTUnwrap(store.catalog.capturePairs(inLibrary: bibliotheque.id).first)
        try store.catalog.setCapturePairSeparated(
            true, libraryID: bibliotheque.id, folderKey: pair.folderKey, stemKey: pair.stemKey
        )
        try CapturePairRefresh.refresh(
            catalog: store.catalog, libraryID: bibliotheque.id, root: library.root, reader: RecordingFacts()
        )
        let again = try XCTUnwrap(store.catalog.capturePairs(inLibrary: bibliotheque.id).first)
        XCTAssertTrue(again.separated)
        XCTAssertEqual(again.jpegAssetID, jpeg.id)
        XCTAssertEqual(again.dngAssetID, dng.id)
        let ratings = try store.rawQuery("SELECT asset_id, stars FROM cull_rating ORDER BY asset_id")
        XCTAssertEqual(ratings, [[String(jpeg.id), "2"], [String(dng.id), "5"]])
    }

    private func photo(_ path: String, _ ext: String) -> DiscoveredPhoto {
        DiscoveredPhoto(
            relativePath: path, fileExtension: ext, byteSize: 4,
            modifiedAt: Date(), state: ext == "dng" ? .unreadable : .present
        )
    }
}

private final class RecordingFacts: CaptureFactsReading, @unchecked Sendable {
    private let lock = NSLock()
    private var names: [String] = []
    var byName: [String: CaptureFacts] = [:]

    func facts(at url: URL) -> CaptureFacts {
        lock.lock()
        names.append(url.lastPathComponent)
        lock.unlock()
        return byName[url.lastPathComponent] ?? .absent
    }

    var opened: [String] {
        lock.lock()
        defer { lock.unlock() }
        return names
    }
}
