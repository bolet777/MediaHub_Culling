import CullingCore
import CullingTestSupport
import XCTest

/// Note personnelle : schéma, une photo, groupe, indépendance des décisions.
final class RatingCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Notes")
        photos = try store.insertPhotos(6, inLibrary: library.id)
    }

    override func tearDown() { store?.remove() }

    private func rows() throws -> [[String]] {
        try store.rawQuery("SELECT asset_id, stars, updated_at FROM cull_rating ORDER BY asset_id")
    }

    func testTheMigrationCreatesTheTableAndRejectsAnIllegalStar() throws {
        let columns = try store.rawQuery("SELECT name FROM pragma_table_info('cull_rating') ORDER BY cid").map(\.[0])
        XCTAssertEqual(columns, ["asset_id", "stars", "updated_at"])
        XCTAssertThrowsError(try store.rawExecute("INSERT INTO cull_rating (asset_id, stars, updated_at) VALUES (1, 0, 1)"))
        XCTAssertThrowsError(try store.rawExecute("INSERT INTO cull_rating (asset_id, stars, updated_at) VALUES (1, 6, 1)"))
        XCTAssertThrowsError(try store.rawExecute("INSERT INTO cull_rating (asset_id, stars) VALUES (1, 3)"))
        XCTAssertEqual(try rows(), [])
        XCTAssertNil(PhotoRating(0))
        XCTAssertEqual(PhotoRating(5)?.value, 5)
    }

    func testAnOldCatalogueGainsTheTableWithoutTouchingDecisions() throws {
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 10))
        let before = try store.rawDecisionRows()
        try store.rawExecute("DROP TABLE cull_rating; DELETE FROM grdb_migrations WHERE identifier = 'v10-cull-rating';")
        _ = try store.reopen()
        XCTAssertEqual(try store.rawQuery("SELECT name FROM sqlite_master WHERE name = 'cull_rating'"), [["cull_rating"]])
        XCTAssertEqual(try store.rawDecisionRows(), before)
        XCTAssertEqual(try rows(), [])
        let identifiers = try store.rawQuery("SELECT identifier FROM grdb_migrations ORDER BY identifier").map(\.[0])
        XCTAssertTrue(identifiers.contains("v10-cull-rating"))
        XCTAssertEqual(identifiers.last, "v9-src-root-hidden")
    }

    func testOnePhotoIsWrittenReplacedClearedAndNotRewritten() throws {
        let photo = photos[0]
        let first = Date(timeIntervalSince1970: 100)
        XCTAssertEqual(try catalog.setRating(PhotoRating(3), forPhoto: photo.id, at: first), .changed)
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(3))
        let written = try rows()
        XCTAssertEqual(try catalog.setRating(PhotoRating(3), forPhoto: photo.id, at: Date(timeIntervalSince1970: 200)), .unchanged)
        XCTAssertEqual(try rows(), written, "la même note ne réécrit pas la date")
        XCTAssertEqual(try catalog.setRating(PhotoRating(1), forPhoto: photo.id, at: Date(timeIntervalSince1970: 300)), .changed)
        XCTAssertEqual(try rows().map(\.[1]), ["1"])
        XCTAssertEqual(try catalog.setRating(nil, forPhoto: photo.id, at: Date(timeIntervalSince1970: 400)), .changed)
        XCTAssertEqual(try rows(), [])
        XCTAssertEqual(try catalog.setRating(nil, forPhoto: photo.id), .unchanged)
        XCTAssertEqual(try catalog.setRating(PhotoRating(4), forPhoto: 9_999), .photoNotFound)
        XCTAssertEqual(try rows(), [])
    }

    func testARatingDoesNotTouchADecisionAndADecisionDoesNotTouchARating() throws {
        try catalog.setDecision(.reject, forPhoto: photos[1].id, at: Date(timeIntervalSince1970: 50))
        let decisions = try store.rawQuery("SELECT * FROM cull_decision ORDER BY asset_id")
        try catalog.setRating(PhotoRating(5), forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 60))
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_decision ORDER BY asset_id"), decisions)
        let ratings = try rows()
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 70))
        XCTAssertEqual(try rows(), ratings)
    }

    func testTwoLibrariesDoNotShareARating() throws {
        let other = try store.addLibrary(name: "Autre")
        let there = try store.insertPhotos(1, inLibrary: other.id, folder: "q")
        try catalog.setRating(PhotoRating(2), forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1))
        XCTAssertEqual(try catalog.ratings(inLibrary: library.id)[photos[0].id], PhotoRating(2))
        XCTAssertTrue(try catalog.ratings(inLibrary: other.id).isEmpty)
        XCTAssertNil(try catalog.rating(forPhoto: there[0].id))
    }

    func testTwentyRatingsRoundTrip() throws {
        for index in 0 ..< 20 {
            _ = try store.insertPhotos(1, inLibrary: library.id, folder: "lot\(index)")
        }
        let added = try catalog.photos(inLibrary: library.id).filter { $0.relativePath.hasPrefix("lot") }
        XCTAssertEqual(added.count, 20)
        for (index, photo) in added.enumerated() {
            try catalog.setRating(PhotoRating((index % 5) + 1), forPhoto: photo.id, at: Date(timeIntervalSince1970: Double(index)))
        }
        _ = try store.reopen()
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating"), [["20"]])
    }

    func testAGroupIsOneTransactionAndAFailureWritesNothing() throws {
        let date = Date(timeIntervalSince1970: 80)
        for photo in photos { try catalog.setRating(PhotoRating(1), forPhoto: photo.id, at: date) }
        let before = try rows()
        try store.rawExecute("""
            CREATE TRIGGER abort_rating BEFORE UPDATE ON cull_rating
            WHEN NEW.asset_id = \(photos[2].id)
            BEGIN SELECT RAISE(ABORT, 'milieu'); END;
            """)
        XCTAssertThrowsError(try catalog.setRatings(
            photos.map { RatingChange(photoID: $0.id, stars: PhotoRating(5)) }, at: Date(timeIntervalSince1970: 90)
        ))
        XCTAssertEqual(try rows(), before)
    }

    func testAGroupKeepsTheFirstDuplicateSkipsAMissingPhotoAndRestores() throws {
        let date = Date(timeIntervalSince1970: 10)
        let result = try catalog.setRatings([
            RatingChange(photoID: photos[0].id, stars: PhotoRating(4)),
            RatingChange(photoID: photos[0].id, stars: PhotoRating(1)),
            RatingChange(photoID: photos[1].id, stars: nil),
            RatingChange(photoID: 9_999, stars: PhotoRating(2)),
        ], at: date)
        XCTAssertEqual(result.changed, [photos[0].id])
        XCTAssertEqual(result.unchanged, [photos[1].id])
        XCTAssertEqual(result.missing, [9_999])
        XCTAssertEqual(try catalog.rating(forPhoto: photos[0].id), PhotoRating(4))
        let empty = try catalog.setRatings([], at: date)
        XCTAssertEqual(empty, GroupRatingResult(changed: [], unchanged: [], missing: [], previous: []))
        let back = try catalog.setRatings(
            result.previous.map { RatingChange(photoID: $0.photoID, stars: $0.stars) }, at: Date(timeIntervalSince1970: 11)
        )
        XCTAssertEqual(back.changed, [photos[0].id])
        XCTAssertNil(try catalog.rating(forPhoto: photos[0].id))
    }

    func testOnePhotoAndAGroupOfOneWriteTheSameRow() throws {
        try catalog.setRating(PhotoRating(2), forPhoto: photos[3].id, at: Date(timeIntervalSince1970: 5))
        try catalog.setRating(nil, forPhoto: photos[3].id, at: Date(timeIntervalSince1970: 6))
        let grouped = try catalog.setRatings(
            [RatingChange(photoID: photos[3].id, stars: PhotoRating(2))], at: Date(timeIntervalSince1970: 5)
        )
        XCTAssertEqual(grouped.changed, [photos[3].id])
        let written = try rows()
        XCTAssertEqual(written.map { [$0[0], $0[1]] }, [["\(photos[3].id)", "2"]])
        XCTAssertTrue(written[0][2].hasPrefix("5"))
    }
}
