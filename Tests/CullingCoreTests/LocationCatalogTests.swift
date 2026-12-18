import CullingCore
import CullingTestSupport
import XCTest

/// Slice 085 : `src_location`, rangée dans la transaction de la lecture des mots-clés, comme `src_capture` (080).
final class LocationCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []
    private var catalog: Catalog { store.catalog }

    private let tour = GPSPosition(latitude: 48.858375, longitude: 2.29448)!
    private let sydney = GPSPosition(latitude: -33.8688, longitude: 151.2093)!

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Lieux")
        photos = try store.insertPhotos(4, inLibrary: library.id)
    }

    override func tearDown() { store?.remove() }

    /// Lecture complète (personnes, date) : seule la position décide de la relecture.
    private func read(_ photo: Photo, _ location: LocationRead?, status: ImageMetadataStatus = .read) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: status,
            keywords: [], people: PeopleExtraction(), capture: status == .unreadable ? .unreadable : .undated,
            location: location
        )
    }

    private func need() throws -> Set<Int64> {
        Set(try catalog.photosNeedingKeywordRead(inLibrary: library.id).map(\.id))
    }

    func testEachStatusIsStoredAndReadBack() throws {
        try catalog.writeKeywordRead(read(photos[0], .located(tour)), forPhoto: photos[0].id)
        try catalog.writeKeywordRead(read(photos[1], .located(sydney)), forPhoto: photos[1].id)
        try catalog.writeKeywordRead(read(photos[2], .unlocated), forPhoto: photos[2].id)
        try catalog.writeKeywordRead(read(photos[3], .unreadable, status: .unreadable), forPhoto: photos[3].id)
        XCTAssertEqual(try catalog.locationRead(forPhoto: photos[0].id), .located(tour))
        XCTAssertEqual(try catalog.locationRead(forPhoto: photos[1].id), .located(sydney), "valeurs signées")
        XCTAssertEqual(try catalog.locationRead(forPhoto: photos[2].id), .unlocated)
        XCTAssertEqual(try catalog.locationRead(forPhoto: photos[3].id), .unreadable)
        XCTAssertEqual(
            try store.rawQuery("SELECT status, latitude IS NULL, longitude IS NULL FROM src_location ORDER BY asset_id"),
            [["located", "0", "0"], ["located", "0", "0"], ["unlocated", "1", "1"], ["unreadable", "1", "1"]]
        )
        XCTAssertEqual(try catalog.locationSummary(inLibrary: library.id), LocationSummary(located: 2, unlocated: 1, unreadable: 1))
    }

    func testAPhotoWithoutAPositionReadNeedsReadingOnceAndOnlyOnce() throws {
        for photo in photos { try catalog.writeKeywordRead(read(photo, nil), forPhoto: photo.id) }
        XCTAssertEqual(try need(), Set(photos.map(\.id)), "position jamais lue : à relire, même avec la date lue")
        XCTAssertEqual(try catalog.locationSummary(inLibrary: library.id), LocationSummary(unread: 4))
        for photo in photos { try catalog.writeKeywordRead(read(photo, .unlocated), forPhoto: photo.id) }
        XCTAssertEqual(try need(), [], "une ligne pour chaque photo lue, même sans position : plus rien à relire")
    }

    func testUnlocatedAndUnreadablePhotosAreRetriedOnlyByTheExistingRules() throws {
        for photo in photos { try catalog.writeKeywordRead(read(photo, .unlocated), forPhoto: photo.id) }
        try catalog.writeKeywordRead(read(photos[0], .unreadable, status: .unreadable), forPhoto: photos[0].id)
        XCTAssertEqual(try need(), [])
        XCTAssertEqual(
            Set(try catalog.photosNeedingKeywordRead(inLibrary: library.id, retryUnreadable: true).map(\.id)), [photos[0].id]
        )
        XCTAssertEqual(
            Set(try catalog.photosNeedingKeywordRead(inLibrary: library.id, rereadAll: true).map(\.id)), Set(photos.map(\.id)),
            "« Actualiser » relit tout (084)"
        )
    }

    func testANewReadReplacesThePositionEvenWithNone() throws {
        try catalog.writeKeywordRead(read(photos[0], .located(tour)), forPhoto: photos[0].id)
        try catalog.writeKeywordRead(read(photos[0], .located(sydney)), forPhoto: photos[0].id)
        XCTAssertEqual(try catalog.locationRead(forPhoto: photos[0].id), .located(sydney))
        try catalog.writeKeywordRead(read(photos[0], .unlocated), forPhoto: photos[0].id)
        XCTAssertEqual(try catalog.locationRead(forPhoto: photos[0].id), .unlocated)
        try catalog.writeKeywordRead(read(photos[0], nil), forPhoto: photos[0].id)
        XCTAssertNil(try catalog.locationRead(forPhoto: photos[0].id), "une lecture sans position n'en garde pas une ancienne")
    }

    func testAPositionOfAnUnreadImageIsRefusedAndNothingIsWritten() throws {
        XCTAssertThrowsError(
            try catalog.writeKeywordRead(read(photos[0], .located(tour), status: .unreadable), forPhoto: photos[0].id)
        )
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_meta"), [["0"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_capture"), [["0"]], "ni la date, même transaction")
        XCTAssertNil(try catalog.locationRead(forPhoto: photos[0].id))
    }

    func testUnsupportedFormatsMayStillBeLocated() throws {
        try catalog.writeKeywordRead(read(photos[0], .located(tour), status: .unsupported), forPhoto: photos[0].id)
        XCTAssertEqual(try catalog.locationRead(forPhoto: photos[0].id), .located(tour))
    }

    func testTheConstraintsRefuseInconsistentRows() throws {
        let id = photos[0].id
        for sql in [
            "INSERT INTO src_location VALUES (\(id), 'located', NULL, NULL)",
            "INSERT INTO src_location VALUES (\(id), 'located', 48.8, NULL)",
            "INSERT INTO src_location VALUES (\(id), 'unlocated', 48.8, 2.3)",
            "INSERT INTO src_location VALUES (\(id), 'unreadable', NULL, 2.3)",
            "INSERT INTO src_location VALUES (\(id), 'autre', NULL, NULL)",
            "INSERT INTO src_location VALUES (\(id), 'located', 91, 2.3)",
            "INSERT INTO src_location VALUES (\(id), 'located', 48.8, -180.5)",
            "INSERT INTO src_location VALUES (\(id), 'located', 0, 0)",
        ] {
            XCTAssertThrowsError(try store.rawExecute(sql), sql)
        }
        XCTAssertNoThrow(try store.rawExecute("INSERT INTO src_location VALUES (\(id), 'located', -90, 180)"))
    }

    func testClearingTheIndexAndRemovingAPhotoEraseItsPosition() throws {
        for photo in photos { try catalog.writeKeywordRead(read(photo, .located(tour)), forPhoto: photo.id) }
        let other = try store.addLibrary(name: "Autre")
        let kept = try store.insertPhotos(1, inLibrary: other.id)[0]
        try catalog.writeKeywordRead(read(kept, .located(sydney)), forPhoto: kept.id)

        _ = try catalog.removePhotos(inLibrary: library.id, notIn: Set(photos.dropFirst().map(\.relativePath)))
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_location WHERE asset_id = \(photos[0].id)"), [["0"]])

        try catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try catalog.locationSummary(inLibrary: library.id), LocationSummary(unread: 3))
        XCTAssertEqual(try catalog.locationRead(forPhoto: kept.id), .located(sydney), "l'autre bibliothèque garde ses positions")
    }

    func testTheV25MigrationAddsOnlyItsTableOnAnExistingCatalogue() throws {
        for photo in photos { try catalog.writeKeywordRead(read(photo, .located(tour)), forPhoto: photo.id) }
        try catalog.setDecision(.keep, forPhoto: photos[0].id)
        // Catalogue de la v24 : sans la table ni l'enregistrement de sa migration.
        try store.rawExecute("DROP TABLE src_location; DELETE FROM grdb_migrations WHERE identifier = 'v25-src-location';")
        let tables = ["src_asset", "src_meta", "src_capture", "src_person_read", "cull_decision"]
        let before = try tables.map { try store.rawQuery("SELECT * FROM \($0) ORDER BY 1") }

        let reopened = try store.reopen()
        XCTAssertEqual(try tables.map { try store.rawQuery("SELECT * FROM \($0) ORDER BY 1") }, before)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_location"), [["0"]], "aucune ligne créée par la migration")
        XCTAssertEqual(
            Set(try reopened.photosNeedingKeywordRead(inLibrary: library.id).map(\.id)), Set(photos.map(\.id)),
            "chaque photo est à relire une fois pour sa position"
        )
        XCTAssertEqual(try reopened.locationSummary(inLibrary: library.id), LocationSummary(unread: 4))
    }

    @MainActor
    func testTheObservationFollowsOnePhoto() async throws {
        var received: [LocationRead?] = []
        let first = expectation(description: "première livraison")
        let second = expectation(description: "position rangée")
        let subscription = catalog.observeLocationRead(forPhoto: photos[0].id) { read in
            received.append(read)
            if received.count == 1 { first.fulfill() }
            if received.count == 2 { second.fulfill() }
        }
        defer { subscription.cancel() }
        await fulfillment(of: [first], timeout: 5)
        try catalog.writeKeywordRead(read(photos[1], .located(sydney)), forPhoto: photos[1].id)
        try catalog.writeKeywordRead(read(photos[0], .located(tour)), forPhoto: photos[0].id)
        await fulfillment(of: [second], timeout: 5)
        XCTAssertEqual(received, [nil, .located(tour)], "une autre photo ne livre rien")
    }
}
