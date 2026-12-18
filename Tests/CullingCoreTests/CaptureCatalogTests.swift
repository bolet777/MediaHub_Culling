import CullingCore
import CullingTestSupport
import XCTest

/// Slice 080 : `src_capture`, rangée dans la transaction de la lecture des mots-clés.
final class CaptureCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []
    private var catalog: Catalog { store.catalog }

    private let march = CaptureDay(year: 2024, month: 3, day: 17)!

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Dates")
        photos = try store.insertPhotos(4, inLibrary: library.id)
    }

    override func tearDown() { store?.remove() }

    private func read(_ photo: Photo, _ capture: CaptureRead?, status: ImageMetadataStatus = .read) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: status,
            keywords: [], people: PeopleExtraction(), capture: capture,
            // Slice 085 : une lecture qui porte une date porte aussi une position ; sans cela, la photo reste à relire.
            location: capture == nil ? nil : (status == .unreadable ? .unreadable : .unlocated)
        )
    }

    private func need() throws -> Set<Int64> {
        Set(try catalog.photosNeedingKeywordRead(inLibrary: library.id).map(\.id))
    }

    func testEachStatusIsStoredAndReadBack() throws {
        try catalog.writeKeywordRead(read(photos[0], .dated(march, .original)), forPhoto: photos[0].id)
        try catalog.writeKeywordRead(read(photos[1], .dated(march, .digitized)), forPhoto: photos[1].id)
        try catalog.writeKeywordRead(read(photos[2], .undated), forPhoto: photos[2].id)
        try catalog.writeKeywordRead(read(photos[3], .unreadable, status: .unreadable), forPhoto: photos[3].id)
        XCTAssertEqual(try catalog.captureRead(forPhoto: photos[0].id), .dated(march, .original))
        XCTAssertEqual(try catalog.captureRead(forPhoto: photos[1].id), .dated(march, .digitized))
        XCTAssertEqual(try catalog.captureRead(forPhoto: photos[2].id), .undated)
        XCTAssertEqual(try catalog.captureRead(forPhoto: photos[3].id), .unreadable)
        XCTAssertEqual(
            try store.rawQuery("SELECT status, capture_day, source FROM src_capture ORDER BY asset_id"),
            [["dated", "2024-03-17", "original"], ["dated", "2024-03-17", "digitized"],
             ["undated", "NULL", "NULL"], ["unreadable", "NULL", "NULL"]]
        )
        XCTAssertEqual(try catalog.captureDays(inLibrary: library.id), [photos[0].id: march, photos[1].id: march])
        XCTAssertEqual(try catalog.captureSummary(inLibrary: library.id), CaptureSummary(dated: 2, undated: 1, unreadable: 1))
    }

    func testAPhotoWithoutADateReadNeedsReadingOnceAndOnlyOnce() throws {
        for photo in photos { try catalog.writeKeywordRead(read(photo, nil), forPhoto: photo.id) }
        XCTAssertEqual(try need(), Set(photos.map(\.id)), "date jamais lue : à relire")
        XCTAssertEqual(try catalog.captureSummary(inLibrary: library.id), CaptureSummary(unread: 4))
        for photo in photos { try catalog.writeKeywordRead(read(photo, .undated), forPhoto: photo.id) }
        XCTAssertEqual(try need(), [], "une ligne pour chaque photo lue, même sans date : plus rien à relire")
    }

    func testUndatedAndUnreadablePhotosAreRetriedOnlyByTheExistingRules() throws {
        for photo in photos { try catalog.writeKeywordRead(read(photo, .undated), forPhoto: photo.id) }
        try catalog.writeKeywordRead(read(photos[0], .unreadable, status: .unreadable), forPhoto: photos[0].id)
        XCTAssertEqual(try need(), [])
        XCTAssertEqual(
            Set(try catalog.photosNeedingKeywordRead(inLibrary: library.id, retryUnreadable: true).map(\.id)), [photos[0].id]
        )
    }

    func testANewReadReplacesTheDateEvenWithNoDate() throws {
        try catalog.writeKeywordRead(read(photos[0], .dated(march, .original)), forPhoto: photos[0].id)
        try catalog.writeKeywordRead(read(photos[0], .undated), forPhoto: photos[0].id)
        XCTAssertEqual(try catalog.captureRead(forPhoto: photos[0].id), .undated)
        try catalog.writeKeywordRead(read(photos[0], nil), forPhoto: photos[0].id)
        XCTAssertNil(try catalog.captureRead(forPhoto: photos[0].id), "une lecture sans date n'en garde pas une ancienne")
    }

    func testADateOfAnUnreadImageIsRefusedAndNothingIsWritten() throws {
        XCTAssertThrowsError(
            try catalog.writeKeywordRead(read(photos[0], .dated(march, .original), status: .unreadable), forPhoto: photos[0].id)
        )
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_meta"), [["0"]])
        XCTAssertNil(try catalog.captureRead(forPhoto: photos[0].id))
    }

    func testUnsupportedFormatsMayStillBeDated() throws {
        try catalog.writeKeywordRead(read(photos[0], .dated(march, .original), status: .unsupported), forPhoto: photos[0].id)
        XCTAssertEqual(try catalog.captureRead(forPhoto: photos[0].id), .dated(march, .original))
    }

    func testTheConstraintsRefuseInconsistentRows() throws {
        let id = photos[0].id
        for sql in [
            "INSERT INTO src_capture VALUES (\(id), 'dated', NULL, 'original')",
            "INSERT INTO src_capture VALUES (\(id), 'dated', '2024-03-17', NULL)",
            "INSERT INTO src_capture VALUES (\(id), 'undated', '2024-03-17', NULL)",
            "INSERT INTO src_capture VALUES (\(id), 'undated', NULL, 'original')",
            "INSERT INTO src_capture VALUES (\(id), 'autre', NULL, NULL)",
            "INSERT INTO src_capture VALUES (\(id), 'dated', '2024-03-17', 'tiff')",
        ] {
            XCTAssertThrowsError(try store.rawExecute(sql), sql)
        }
        XCTAssertNoThrow(try store.rawExecute("INSERT INTO src_capture VALUES (\(id), 'dated', '2024-03-17', 'original')"))
    }

    func testClearingTheIndexAndRemovingAPhotoEraseItsDate() throws {
        for photo in photos { try catalog.writeKeywordRead(read(photo, .dated(march, .original)), forPhoto: photo.id) }
        let other = try store.addLibrary(name: "Autre")
        let kept = try store.insertPhotos(1, inLibrary: other.id)[0]
        try catalog.writeKeywordRead(read(kept, .undated), forPhoto: kept.id)

        _ = try catalog.removePhotos(inLibrary: library.id, notIn: Set(photos.dropFirst().map(\.relativePath)))
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_capture WHERE asset_id = \(photos[0].id)"), [["0"]])

        try catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try catalog.captureDays(inLibrary: library.id), [:])
        XCTAssertEqual(try catalog.captureRead(forPhoto: kept.id), .undated, "l'autre bibliothèque garde ses dates")
    }

    func testTheV24MigrationAddsOnlyItsTableOnAnExistingCatalogue() throws {
        for photo in photos { try catalog.writeKeywordRead(read(photo, .dated(march, .original)), forPhoto: photo.id) }
        try catalog.setDecision(.keep, forPhoto: photos[0].id)
        // Catalogue de la v23 : sans la table ni l'enregistrement de sa migration.
        try store.rawExecute("DROP TABLE src_capture; DELETE FROM grdb_migrations WHERE identifier = 'v24-src-capture';")
        let tables = ["src_asset", "src_meta", "src_person_read", "cull_decision"]
        let before = try tables.map { try store.rawQuery("SELECT * FROM \($0) ORDER BY 1") }

        let reopened = try store.reopen()
        XCTAssertEqual(try tables.map { try store.rawQuery("SELECT * FROM \($0) ORDER BY 1") }, before)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_capture"), [["0"]], "aucune ligne créée par la migration")
        XCTAssertEqual(
            Set(try reopened.photosNeedingKeywordRead(inLibrary: library.id).map(\.id)), Set(photos.map(\.id)),
            "chaque photo est à relire une fois pour sa date"
        )
        XCTAssertEqual(try reopened.captureSummary(inLibrary: library.id), CaptureSummary(unread: 4))
    }
}
