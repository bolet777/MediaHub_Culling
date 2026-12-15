import CullingCore
import CullingTestSupport
import XCTest

/// Relecture d'une note. Slice 072 : le dernier changement gagne ; une note de fichier lisible
/// qui a bougé devient la note de Culling, même si une note locale attendait d'être écrite.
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

    func testAPendingLocalRatingYieldsToAFileThatMoves() throws {
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .needsWrite)
        try catalog.recordReadRatings([photo.id: read(.stars(5))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(5), "la note du fichier, plus récente, gagne")
        let state = try XCTUnwrap(try catalog.ratingSync(forPhoto: photo.id))
        XCTAssertEqual(state.relation, .synced)
        XCTAssertEqual(state.agreedStars, 5)
    }

    func testAWrittenThenChangedLocalRatingYieldsToAFileChangedElsewhere() throws {
        try catalog.setRating(PhotoRating(2), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
        try catalog.setRating(PhotoRating(3), forPhoto: photo.id)
        try catalog.reconcileCurrentRating(forPhoto: photo.id)
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .needsWrite)
        try catalog.recordReadRatings([photo.id: read(.stars(4))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(4))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
    }

    func testAPendingLocalRatingStaysWhileTheFileNoteDoesNotMove() throws {
        try catalog.setRating(PhotoRating(3), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(2))], at: Date(timeIntervalSince1970: 10))
        try catalog.recordReadRatings([photo.id: read(.stars(2))], at: Date(timeIntervalSince1970: 20))
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(3))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .needsWrite)
    }

    func testAPendingClearYieldsToAFileThatGainsStars() throws {
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        try catalog.clearRating(forPhoto: photo.id, identity: "stars:2")
        try catalog.reconcileCurrentRating(forPhoto: photo.id)
        XCTAssertNil(try catalog.rating(forPhoto: photo.id))
        try catalog.recordReadRatings([photo.id: read(.stars(5))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(5))
    }

    /// SC-001 : aucune combinaison d'état, de note locale et de note de fichier ne produit un conflit.
    func testTheRulesNeverProduceAConflict() {
        let tokens: [ExternalRatingToken] = [.absent, .zero, .stars(1), .stars(3), .stars(5), .rejected, .invalid, .unreadable]
        let codes: [String?] = [nil, "absent", "zero", "stars:1", "stars:3", "stars:5"]
        var states: [RatingSyncState?] = [nil]
        for agreed in [true, false] { for code in codes { for stars in [nil, 1, 3] as [Int?] { for clear in [true, false] {
            states.append(RatingSyncState(
                agreed: agreed, agreedCode: agreed ? code : nil, agreedStars: stars, agreedClear: clear,
                pendingFileCode: agreed ? nil : code, relation: agreed ? .synced : .needsWrite, observedCode: code
            ))
        } } } }
        for token in tokens { for state in states { for local in [nil, 1, 3, 5] as [Int?] { for clear in [true, false] {
            for previous in codes {
                let external = ExternalRatingRules.external(from: read(token))
                let decision = RatingSyncRules.reconcile(
                    localStars: local, localClear: clear, external: external, state: state, previousFileCode: previous
                )
                XCTAssertNotEqual(decision.relation, .conflict, "\(token) \(String(describing: state)) \(String(describing: local)) \(clear)")
            }
        } } } }
    }

    /// Migration 072 : un accord « conflit » enregistré avant la slice est rapproché ; la note du fichier gagne.
    func testTheMigrationAdoptsTheFileNoteOfAnOldConflict() throws {
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(1))])
        try store.rawExecute("UPDATE cull_rating_sync SET relation = 'conflict', pending_file_code = 'stars:2' WHERE asset_id = \(photo.id)")
        try store.rawExecute("DELETE FROM grdb_migrations WHERE identifier = 'v21-rating-conflicts-adopt'")
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .conflict)
        let reopened = try store.reopen()
        XCTAssertEqual(try reopened.rating(forPhoto: photo.id), PhotoRating(1))
        XCTAssertEqual(try reopened.ratingSync(forPhoto: photo.id)?.relation, .synced)
    }

    /// Slice 072 : un fichier annexe ne compte pas ; seule l'image donne la note.
    func testASidecarTokenIsIgnored() throws {
        let image = FileRatingRead(imageToken: .stars(2), imageFailed: false, sidecarToken: .stars(5), sidecarFailed: false)
        XCTAssertEqual(ExternalRatingRules.external(from: image).token, .stars(2))
        XCTAssertEqual(ExternalRatingRules.external(from: image).source, .file)
        let broken = FileRatingRead(imageToken: .stars(3), imageFailed: false, sidecarToken: .unreadable, sidecarFailed: true)
        XCTAssertNil(ExternalRatingRules.external(from: broken).review, "un annexe illisible ne rend pas la note à vérifier")
        try catalog.recordReadRatings([photo.id: image])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), nil)
        XCTAssertEqual(
            ExternalRatingRules.display(stars: nil, clearIdentity: nil, external: ExternalRatingRules.external(from: image)),
            .stars(2, provenance: .file, differs: false, review: nil)
        )
    }

    func testAnExternalChangeWithNoLocalRatingIsAdopted() throws {
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        XCTAssertNil(try catalog.rating(forPhoto: photo.id))
        try catalog.recordReadRatings([photo.id: read(.stars(1))])
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(1))
        XCTAssertEqual(try catalog.ratingSync(forPhoto: photo.id)?.relation, .synced)
    }

    func testAnOlderReadDoesNotReplaceANewerFileNote() throws {
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        let first = Date(timeIntervalSince1970: 1_700_000_200)
        let moved = Date(timeIntervalSince1970: 1_700_000_300)
        let older = Date(timeIntervalSince1970: 1_700_000_100)
        let newer = Date(timeIntervalSince1970: 1_700_000_400)
        try catalog.recordReadRatings([photo.id: read(.stars(2))], at: first)
        try catalog.recordReadRatings([photo.id: read(.stars(5))], at: moved)
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(5), "slice 072 : le fichier a bougé, sa note gagne")
        XCTAssertEqual(try imageToken(), .stars(5))

        try catalog.recordReadRatings([photo.id: read(.stars(1))], at: older)
        XCTAssertEqual(try imageToken(), .stars(5))
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(5), "une lecture plus ancienne ne change rien")

        let keyword = PhotoKeywordRead(
            imageSize: 10, imageMTime: 1_700_000_000, imageStatus: .read, sidecars: [], keywords: [],
            people: PeopleExtraction(),
            fileRating: read(.stars(1)),
            readAt: older
        )
        XCTAssertEqual(try catalog.writeKeywordRead(keyword, forPhoto: photo.id), .written)
        XCTAssertEqual(try imageToken(), .stars(5), "une lecture de mots-clés plus ancienne ne réécrit pas la note")
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(5))

        try catalog.recordReadRatings([photo.id: read(.stars(1))], at: newer)
        XCTAssertEqual(try imageToken(), .stars(1), "une lecture plus récente remplace la note du fichier")
        XCTAssertEqual(try catalog.rating(forPhoto: photo.id), PhotoRating(1))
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
