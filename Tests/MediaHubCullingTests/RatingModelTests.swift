import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class RatingModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func rows() throws -> [[String]] {
        try TestCatalog.rawQuery(
            "SELECT asset_id, stars FROM cull_rating ORDER BY asset_id", at: host.databaseURL
        )
    }

    func testAPhotoIsRatedReplacedClearedAndDoesNotAdvance() async throws {
        let path = "2024/03/a.jpg"
        let next = "2024/03/b.jpg"
        try host.select([path])
        let id = try host.id(path)
        let nextID = try host.id(next)
        host.model.setAdvanceAfterDecision(true)
        for stars in 1 ... 5 {
            host.model.rate(PhotoRating(stars))
            await host.waitUntil { self.host.model.notes.ratings[id]?.value == stars }
            XCTAssertEqual(host.model.selectedPhotoID, id)
        }
        host.model.rate(PhotoRating(5))
        XCTAssertNil(host.model.groupActions.groupResult)
        host.model.rate(nil)
        await host.waitUntil { self.host.model.notes.ratings[id] == nil }
        XCTAssertEqual(host.model.selectedPhotoID, id)
        // Slice 089 : l'étoile est visible au retour du clic ; la décision suit par son observation.
        await host.waitUntil { self.host.model.decisionState.decisions[id] == .keep }
        XCTAssertEqual(host.model.decisionState.decisions[id], .keep, "la première étoile conserve la photo")
        XCTAssertEqual(try host.decisions().map { $0[1] }, ["keep"])
        host.model.rate(PhotoRating(4))
        await host.waitUntil { self.host.model.notes.ratings[id]?.value == 4 }
        XCTAssertEqual(host.model.selectedPhotoID, id, "noter de nouveau n'avance pas")
        host.model.decide(.maybe)
        await host.waitUntil {
            self.host.model.decisionState.decisions[id] == .maybe && self.host.model.selectedPhotoID == nextID
        }
        XCTAssertEqual(host.model.decisionState.decisions[id], .maybe)
        XCTAssertEqual(host.model.notes.ratings[id]?.value, 4)
    }

    func testTheSameRatingDoesNotRewriteAndAMissingPhotoWritesNothing() async throws {
        let path = "2024/03/c.jpg"
        try host.select([path])
        let id = try host.id(path)
        host.model.rate(PhotoRating(2))
        await host.waitUntil { self.host.model.notes.ratings[id]?.value == 2 }
        let before = try TestCatalog.rawQuery("SELECT * FROM cull_rating", at: host.databaseURL)
        host.model.rate(PhotoRating(2))
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT * FROM cull_rating", at: host.databaseURL), before)
        try TestCatalog.rawExecute("DELETE FROM src_asset WHERE id = \(id)", at: host.databaseURL)
        host.model.rate(PhotoRating(5))
        XCTAssertEqual(
            host.model.decisionState.decisionError,
            "Cette photo n'est plus dans la bibliothèque. Aucune note n'a été enregistrée."
        )
        XCTAssertEqual(host.model.selectedPhotoID, id)
        XCTAssertEqual(try rows().map(\.[1]), ["2"])
    }

    func testTheViewerAndTheActivePaneRateOnlyTheShownPhoto() async throws {
        let left = "vrac/e.jpg"
        let right = "vrac/f.jpg"
        try host.select([left])
        let leftID = try host.id(left)
        host.model.openViewer()
        XCTAssertTrue(host.model.viewerSession.isViewerOpen)
        host.model.rate(PhotoRating(4))
        await host.waitUntil { self.host.model.notes.ratings[leftID]?.value == 4 }
        host.model.closeViewer()
        XCTAssertEqual(host.model.selectedPhotoID, leftID)
        XCTAssertEqual(host.model.notes.ratings[leftID]?.value, 4)

        let rightID = try host.id(right)
        host.model.markOrCompare()
        try host.select([right])
        host.model.markOrCompare()
        XCTAssertTrue(host.model.viewerSession.isComparing)
        XCTAssertEqual(host.model.selectedPhotoID, rightID)
        for stars in 1 ... 5 {
            host.model.rate(PhotoRating(stars))
            await host.waitUntil { self.host.model.notes.ratings[rightID]?.value == stars }
            XCTAssertEqual(host.model.selectedPhotoID, rightID)
            XCTAssertEqual(host.model.notes.ratings[leftID]?.value, 4)
        }
    }
}
