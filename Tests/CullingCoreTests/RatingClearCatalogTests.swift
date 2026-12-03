import CullingCore
import CullingTestSupport
import XCTest

final class RatingClearCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photo: Photo!

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        try catalog.upsertPhotos(
            [DiscoveredPhoto(
                relativePath: "a.jpg", fileExtension: "jpg", byteSize: 10,
                modifiedAt: Date(timeIntervalSince1970: 1), state: .present
            )],
            inLibrary: library.id
        )
        photo = try XCTUnwrap(catalog.photos(inLibrary: library.id).first)
    }

    override func tearDown() { store?.remove() }

    func testDeletingTheStarRowDoesNotInventAClear() throws {
        try catalog.setRating(PhotoRating(3), forPhoto: photo.id)
        XCTAssertEqual(try catalog.setRating(nil, forPhoto: photo.id), .changed)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating_clear"), [["0"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating"), [["0"]])
    }

    func testAnExplicitClearIsDistinctAndReleaseRemovesOnlyTheIntention() throws {
        try catalog.setDecision(.keep, forPhoto: photo.id)
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        XCTAssertEqual(try catalog.clearRating(forPhoto: photo.id, identity: "stars:4"), .changed)
        XCTAssertNil(try catalog.rating(forPhoto: photo.id))
        XCTAssertEqual(try store.rawQuery("SELECT identity FROM cull_rating_clear"), [["stars:4"]])
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .keep)
        let released = try catalog.releaseRatings([photo.id])
        XCTAssertEqual(released.changed, [photo.id])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating_clear"), [["0"]])
        XCTAssertEqual(try catalog.decision(forPhoto: photo.id), .keep)
    }

    func testReopeningAnOldCatalogDoesNotCreateClears() throws {
        try catalog.setRating(PhotoRating(2), forPhoto: photo.id)
        try store.rawExecute("DELETE FROM cull_rating WHERE asset_id = \(photo.id)")
        let reopened = try store.reopen()
        XCTAssertEqual(try reopened.ratingClears(inLibrary: library.id), [:])
        XCTAssertNil(try reopened.rating(forPhoto: photo.id))
    }

    func testAKeywordReadStoresTheFileRatingWithoutACullingNote() throws {
        let read = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, sidecars: [], keywords: [],
            fileRating: FileRatingRead(
                imageToken: .stars(5), imageFailed: false, sidecarToken: nil, sidecarFailed: false
            )
        )
        XCTAssertEqual(try catalog.writeKeywordRead(read, forPhoto: photo.id), .written)
        XCTAssertEqual(try store.rawQuery("SELECT image_token FROM src_file_rating"), [["stars:5"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating"), [["0"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating_clear"), [["0"]])
    }

    func testAFailedRereadKeepsARememberedToken() throws {
        let first = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, sidecars: [], keywords: [],
            fileRating: FileRatingRead(
                imageToken: .stars(4), imageFailed: false, sidecarToken: nil, sidecarFailed: false
            ),
            readAt: Date(timeIntervalSince1970: 10)
        )
        XCTAssertEqual(try catalog.writeKeywordRead(first, forPhoto: photo.id), .written)
        let failed = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .unreadable, sidecars: [], keywords: [],
            fileRating: FileRatingRead(
                imageToken: .unreadable, imageFailed: true, sidecarToken: nil, sidecarFailed: false
            ),
            readAt: Date(timeIntervalSince1970: 20)
        )
        XCTAssertEqual(try catalog.writeKeywordRead(failed, forPhoto: photo.id), .written)
        XCTAssertEqual(
            try store.rawQuery("SELECT image_token, image_failed FROM src_file_rating"),
            [["stars:4", "1"]]
        )
    }

    func testRestorePutsBackAClearAndAStar() throws {
        try catalog.setRating(PhotoRating(1), forPhoto: photo.id, at: Date(timeIntervalSince1970: 5))
        let previous = try catalog.clearRatings([(photo.id, "absent")]).previous
        XCTAssertEqual(try catalog.restoreRatings(previous).changed, [photo.id])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(1))
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating_clear"), [["0"]])
    }
}
