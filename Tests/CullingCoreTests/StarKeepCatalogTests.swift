import CullingCore
import CullingTestSupport
import XCTest

/// Attribution explicite : quatre états, même transaction, note lue, rattrapage.
final class StarKeepCatalogTests: XCTestCase {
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

    func testExplicitStarsKeepUndecidedAndMaybeOnly() throws {
        try catalog.setDecision(.maybe, forPhoto: photos[1].id)
        try catalog.setDecision(.keep, forPhoto: photos[2].id)
        try catalog.setDecision(.reject, forPhoto: photos[3].id)
        let keptBefore = try catalog.decision(forPhoto: photos[2].id)

        for index in 0 ... 3 {
            let assignment = try catalog.assignStars(PhotoRating(index + 1)!, forPhoto: photos[index].id)
            XCTAssertEqual(assignment.rating, .changed)
        }

        XCTAssertEqual(try catalog.decision(forPhoto: photos[0].id), .keep)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[1].id), .keep)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[2].id), keptBefore)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[3].id), .reject)
        XCTAssertNil(try catalog.assignStars(PhotoRating(4)!, forPhoto: photos[2].id).previousDecision)
        XCTAssertNil(try catalog.assignStars(PhotoRating(4)!, forPhoto: photos[3].id).previousDecision)
    }

    func testChoosingTheSameStarsStillKeepsAnUndecidedPhoto() throws {
        try catalog.setRating(PhotoRating(3), forPhoto: photos[0].id)
        let assignment = try catalog.assignStars(PhotoRating(3)!, forPhoto: photos[0].id)
        XCTAssertEqual(assignment.rating, .unchanged)
        XCTAssertEqual(assignment.previousDecision?.decision, nil)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[0].id), .keep)
        XCTAssertEqual(try catalog.rating(forPhoto: photos[0].id), PhotoRating(3))
    }

    func testSetRatingClearAndFileReadDoNotDecide() throws {
        try catalog.setDecision(.maybe, forPhoto: photos[0].id)
        try catalog.setRating(PhotoRating(2), forPhoto: photos[0].id)
        XCTAssertEqual(try catalog.setRating(nil, forPhoto: photos[0].id), .changed)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[0].id), .maybe)

        try catalog.recordReadRatings([
            photos[1].id: FileRatingRead(
                imageToken: .stars(4), imageFailed: false, sidecarToken: nil, sidecarFailed: false
            ),
        ])
        XCTAssertNil(try catalog.decision(forPhoto: photos[1].id))
        _ = try store.reopen()
        XCTAssertNil(try catalog.decision(forPhoto: photos[1].id))
        XCTAssertEqual(try catalog.decision(forPhoto: photos[0].id), .maybe)
    }

    func testAFailedDecisionRollsBackTheRating() throws {
        try store.rawExecute("""
            CREATE TRIGGER abort_keep BEFORE INSERT ON cull_decision
            WHEN NEW.asset_id = \(photos[1].id)
            BEGIN SELECT RAISE(ABORT, 'decision'); END;
            """)
        XCTAssertThrowsError(try catalog.assignStars([
            RatingChange(photoID: photos[0].id, stars: PhotoRating(5)),
            RatingChange(photoID: photos[1].id, stars: PhotoRating(5)),
        ]))
        XCTAssertNil(try catalog.rating(forPhoto: photos[0].id))
        XCTAssertNil(try catalog.rating(forPhoto: photos[1].id))
        XCTAssertNil(try catalog.decision(forPhoto: photos[0].id))
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_decision"), [["0"]])
    }

    func testAMixedGroupRestoresRatingsAndOnlyTheDecisionsItChanged() throws {
        try catalog.setDecision(.maybe, forPhoto: photos[1].id)
        try catalog.setDecision(.keep, forPhoto: photos[2].id)
        try catalog.setDecision(.reject, forPhoto: photos[3].id)
        let assignment = try catalog.assignStars([
            RatingChange(photoID: photos[0].id, stars: PhotoRating(3)),
            RatingChange(photoID: photos[1].id, stars: PhotoRating(3)),
            RatingChange(photoID: photos[2].id, stars: PhotoRating(3)),
            RatingChange(photoID: photos[3].id, stars: PhotoRating(3)),
        ])
        XCTAssertEqual(assignment.decisions.map(\.photoID), [photos[0].id, photos[1].id])
        XCTAssertEqual(assignment.decisions.map(\.decision), [nil, .maybe])
        XCTAssertEqual(try catalog.decision(forPhoto: photos[3].id), .reject)

        let restored = try catalog.restoreStarGesture(
            ratings: assignment.ratings.previous, decisions: assignment.decisions
        )
        XCTAssertEqual(restored.touchedCount, 4)
        XCTAssertNil(try catalog.rating(forPhoto: photos[0].id))
        XCTAssertNil(try catalog.decision(forPhoto: photos[0].id))
        XCTAssertEqual(try catalog.decision(forPhoto: photos[1].id), .maybe)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[2].id), .keep)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[3].id), .reject)
    }

    func testRestoreDoesNotOverwriteADecisionThatMovedOffKeep() throws {
        let assignment = try catalog.assignStars([
            RatingChange(photoID: photos[0].id, stars: PhotoRating(2)),
            RatingChange(photoID: photos[1].id, stars: PhotoRating(2)),
        ])
        try catalog.setDecision(.reject, forPhoto: photos[0].id)
        _ = try catalog.restoreStarGesture(
            ratings: assignment.ratings.previous, decisions: assignment.decisions
        )
        XCTAssertEqual(try catalog.decision(forPhoto: photos[0].id), .reject)
        XCTAssertNil(try catalog.decision(forPhoto: photos[1].id))
        XCTAssertNil(try catalog.rating(forPhoto: photos[0].id))
        XCTAssertNil(try catalog.rating(forPhoto: photos[1].id))
    }

    func testCatchUpCountsOnlyUndecidedKnownStarsAndASecondRunIsEmpty() throws {
        let other = try store.addLibrary(name: "Autre")
        let there = try store.insertPhotos(2, inLibrary: other.id, folder: "q")
        let hidden = try store.addLibrary(name: "Cachée")
        let aside = try store.insertPhotos(1, inLibrary: hidden.id, folder: "h")

        try catalog.setRating(PhotoRating(5), forPhoto: photos[0].id)
        try catalog.setRating(PhotoRating(2), forPhoto: photos[1].id)
        try catalog.setDecision(.maybe, forPhoto: photos[1].id)
        try catalog.setRating(PhotoRating(4), forPhoto: photos[2].id)
        try catalog.setDecision(.reject, forPhoto: photos[2].id)
        try catalog.setRating(PhotoRating(1), forPhoto: photos[3].id)
        try catalog.setDecision(.keep, forPhoto: photos[3].id)
        try catalog.recordReadRatings([
            photos[4].id: FileRatingRead(
                imageToken: .stars(4), imageFailed: false, sidecarToken: nil, sidecarFailed: false
            ),
            photos[5].id: FileRatingRead(
                imageToken: .contradictory, imageFailed: false, sidecarToken: nil, sidecarFailed: false
            ),
        ])
        try catalog.setRating(PhotoRating(3), forPhoto: there[0].id)
        try catalog.recordReadRatings([
            there[0].id: FileRatingRead(
                imageToken: .contradictory, imageFailed: false, sidecarToken: nil, sidecarFailed: false
            ),
        ])
        try catalog.clearRating(forPhoto: there[1].id, identity: "stars:1")
        try catalog.recordReadRatings([
            there[1].id: FileRatingRead(
                imageToken: .stars(1), imageFailed: false, sidecarToken: nil, sidecarFailed: false
            ),
        ])
        try catalog.setRating(PhotoRating(5), forPhoto: aside[0].id)
        try catalog.withdrawLibrary(id: hidden.id)

        let before = try store.rawQuery("SELECT asset_id, stars FROM cull_rating ORDER BY asset_id")
        let counts = try catalog.starKeepCatchUpCounts()
        XCTAssertEqual(counts.map(\.name), ["Autre", "Notes"])
        XCTAssertEqual(counts.map(\.photoCount), [1, 2])

        try catalog.setDecision(.maybe, forPhoto: photos[4].id)
        XCTAssertEqual(try catalog.applyStarKeepCatchUp(), 2)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[0].id), .keep)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[1].id), .maybe)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[2].id), .reject)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[3].id), .keep)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[4].id), .maybe)
        XCTAssertNil(try catalog.decision(forPhoto: photos[5].id))
        XCTAssertEqual(try catalog.decision(forPhoto: there[0].id), .keep)
        XCTAssertNil(try catalog.decision(forPhoto: there[1].id))
        XCTAssertNil(try catalog.decision(forPhoto: aside[0].id))
        XCTAssertEqual(try store.rawQuery("SELECT asset_id, stars FROM cull_rating ORDER BY asset_id"), before)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_pick_sync"), [["0"]])

        XCTAssertEqual(try catalog.applyStarKeepCatchUp(), 0)
        XCTAssertEqual(try catalog.starKeepCatchUpCounts().map(\.photoCount), [0, 0])
    }
}
