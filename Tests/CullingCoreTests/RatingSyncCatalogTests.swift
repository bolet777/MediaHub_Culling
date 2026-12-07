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

    func testAnOlderReadDoesNotReplaceANewerFileNoteOrThePendingLocalNote() throws {
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        let first = Date(timeIntervalSince1970: 1_700_000_200)
        let moved = Date(timeIntervalSince1970: 1_700_000_300)
        let older = Date(timeIntervalSince1970: 1_700_000_100)
        let newer = Date(timeIntervalSince1970: 1_700_000_400)
        try catalog.recordReadRatings([photo.id: read(.stars(2))], at: first)
        try catalog.recordReadRatings([photo.id: read(.stars(5))], at: moved)
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))
        XCTAssertEqual(try imageToken(), .stars(5))

        try catalog.recordReadRatings([photo.id: read(.stars(1))], at: older)
        XCTAssertEqual(try imageToken(), .stars(5))
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))

        let keyword = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1_700_000_000, imageStatus: .read, sidecars: [], keywords: [],
            people: PeopleExtraction(),
            fileRating: read(.stars(1)),
            readAt: older
        )
        XCTAssertEqual(try catalog.writeKeywordRead(keyword, forPhoto: photo.id), .written)
        XCTAssertEqual(try imageToken(), .stars(5), "une lecture de mots-clés plus ancienne ne réécrit pas la note")
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .conflict)

        try catalog.recordReadRatings([photo.id: read(.stars(1))], at: newer)
        XCTAssertEqual(try imageToken(), .stars(1), "une lecture plus récente remplace la note du fichier")
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))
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

    func testAConflictOfTwoAgainstOneBecomesAnAgreementWhenTheFileCatchesUp() throws {
        try catalog.recordReadRatings([photo.id: read(.stars(1))])
        try catalog.setRating(PhotoRating(2), forPhoto: photo.id)
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(2))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .needsWrite)
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        let state = try XCTUnwrap(try catalog.ratingSync(forPhoto: photo.id))
        XCTAssertEqual(state.relation, .synced)
        XCTAssertEqual(state.agreedStars, 2)
        XCTAssertEqual(state.agreedCode, "stars:2")
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(2))
        XCTAssertEqual(try imageToken(), .stars(2))
    }

    func testAnExternalRereadOfTheSameNoteStaysAgreed() throws {
        try catalog.setRating(PhotoRating(2), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(2))], at: Date(timeIntervalSince1970: 10))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
        try catalog.recordReadRatings([photo.id: read(.stars(2))], at: Date(timeIntervalSince1970: 40))
        let state = try XCTUnwrap(try catalog.ratingSync(forPhoto: photo.id))
        XCTAssertEqual(state.relation, .synced)
        XCTAssertEqual(state.agreedStars, 2)
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(2))
        XCTAssertEqual(try catalog.fileRatings(inLibrary: library.id)[photo.id]?.readAt, Date(timeIntervalSince1970: 40))
    }

    func testImageAndSidecarThatAgreeStaySynced() throws {
        let both = FileRatingRead(
            imageToken: .stars(2), imageFailed: false, sidecarToken: .stars(2), sidecarFailed: false
        )
        XCTAssertFalse(ExternalRatingRules.sourcesContradict(both))
        try catalog.recordReadRatings([photo.id: both])
        try catalog.setRating(PhotoRating(2), forPhoto: photo.id)
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(2))
        XCTAssertEqual(try catalog.fileRatings(inLibrary: library.id)[photo.id]?.sidecarToken, .stars(2))
    }

    func testContradictoryFieldsKeepTheLocalNoteAndAreNotStars() throws {
        XCTAssertEqual(ExternalRatingRules.token(xmp: "2.0", microsoft: nil, acdsee: nil), .invalid)
        XCTAssertEqual(ExternalRatingRules.token(xmp: "2", microsoft: "50", acdsee: nil), .contradictory)
        try catalog.setRating(PhotoRating(2), forPhoto: photo.id)
        try catalog.recordReadRatings([
            photo.id: FileRatingRead(
                imageToken: .contradictory, imageFailed: false, sidecarToken: nil, sidecarFailed: false
            ),
        ])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(2))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .unreadable)
        XCTAssertNotEqual(try imageToken(), .stars(2))
    }

    func testAStaleConflictIsRecordedAsAgreedWithoutTouchingTheFileRead() throws {
        try catalog.recordReadRatings([photo.id: read(.stars(1))], at: Date(timeIntervalSince1970: 10))
        try catalog.setRating(PhotoRating(2), forPhoto: photo.id, at: Date(timeIntervalSince1970: 11))
        try catalog.recordReadRatings([photo.id: read(.stars(2))], at: Date(timeIntervalSince1970: 12))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
        let seen = try XCTUnwrap(try catalog.fileRatings(inLibrary: library.id)[photo.id]?.readAt)
        try catalog.reconcileCurrentRating(forPhoto: photo.id, at: Date(timeIntervalSince1970: 30))
        XCTAssertEqual(try catalog.fileRatings(inLibrary: library.id)[photo.id]?.readAt, seen)
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(2))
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

    private func imageToken() throws -> ExternalRatingToken? {
        try catalog.fileRatings(inLibrary: library.id)[photo.id]?.imageToken
    }
}
