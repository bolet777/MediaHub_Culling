import CullingCore
import CullingTestSupport
import XCTest

/// Relecture d'une note : adoption quand seul le fichier a bougé, conflit sinon.
final class RatingSyncCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photo: Photo!

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Notes")
        photo = try store.insertPhotos(1, inLibrary: library.id)[0]
    }

    override func tearDown() { store?.remove() }

    func testAFileOnlyChangeBecomesTheCullingRating() throws {
        try catalog.setRating(PhotoRating(3), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(3))])
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
        try catalog.recordReadRatings([photo.id: read(.stars(5))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(5))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.agreedStars, 5)
    }

    func testARestoreKeepsTheLocalRatingWhenTheFileReturnsToAbsent() throws {
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(4))])
        try catalog.recordFileWrite(
            assetID: photo.id, kind: .local, failure: nil, stars: 4, requestedClear: false,
            backupName: "sauvegarde", writtenSHA256: String(repeating: "a", count: 64),
            contentSHA256: String(repeating: "b", count: 64), adoption: nil, imageToken: .absent
        )
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))
        let restored = try XCTUnwrap(try catalog.ratingSync(forPhoto: photo.id))
        XCTAssertEqual(restored.relation, .needsWrite)
        XCTAssertEqual(restored.pendingFileCode, "absent")
        try catalog.recordReadRatings([photo.id: read(.absent)])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .needsWrite)
    }

    func testAPendingLocalRatingConflictsWhenTheFileMoves() throws {
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .needsWrite)
        try catalog.recordReadRatings([photo.id: read(.stars(5))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4), "la note locale reste")
        let state = try XCTUnwrap(try catalog.ratingSync(forPhoto: photo.id))
        XCTAssertEqual(state.relation, .conflict)
        XCTAssertEqual(state.pendingFileCode, "stars:2")
        let sentence = RatingSyncRules.sentence(localStars: 4, file: .stars(5))
        XCTAssertTrue(sentence.contains("4 étoiles"))
        XCTAssertTrue(sentence.contains("5 étoiles"))
        XCTAssertTrue(sentence.contains("n'a été écrasée"))
    }

    func testAnExternalChangeWithNoLocalRatingIsAdopted() throws {
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        XCTAssertNil(try catalog.rating(forPhoto: photo.id))
        try catalog.recordReadRatings([photo.id: read(.stars(1))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(1))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
    }

    func testAnUnreadableRereadDoesNotReplaceTheLocalRating() throws {
        try catalog.setRating(PhotoRating(3), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(3))])
        try catalog.recordReadRatings([
            photo.id: FileRatingRead(
                imageToken: .unreadable, imageFailed: true, sidecarToken: nil, sidecarFailed: false
            ),
        ])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(3))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .unreadable)
    }

    func testDisplayedCheckListsVisiblePhotosAndTheFocusedOne() {
        let ids = DisplayedFilePlan.identifiers(visible: Array(1 ... 500), focused: [2, 900], cap: 400)
        XCTAssertEqual(ids.count, 401)
        XCTAssertEqual(ids.first, 1)
        XCTAssertEqual(ids.last, 900)
        XCTAssertFalse(ids.contains(401))
    }

    private func read(_ token: ExternalRatingToken) -> FileRatingRead {
        FileRatingRead(imageToken: token, imageFailed: false, sidecarToken: nil, sidecarFailed: false)
    }
}
