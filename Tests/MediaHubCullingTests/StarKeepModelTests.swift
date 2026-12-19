import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class StarKeepModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    func testAStarKeepsThePhotoWithoutAdvancing() async throws {
        let id = try host.id("2024/03/a.jpg")
        try host.select(["2024/03/a.jpg"])
        host.model.setAdvanceAfterDecision(true)
        host.model.rate(PhotoRating(2))
        await host.waitUntil { self.host.model.decisionState.decisions[id] == .keep && self.host.model.notes.ratings[id]?.value == 2 }
        XCTAssertEqual(host.model.selectedPhotoID, id)
        XCTAssertTrue(host.model.presentation.advanceAfterDecision)

        host.model.rate(nil)
        await host.waitUntil { self.host.model.notes.ratings[id] == nil }
        XCTAssertEqual(host.model.decisionState.decisions[id], .keep)
        XCTAssertEqual(host.model.selectedPhotoID, id)
    }

    func testOpeningARatedPhotoAndReadingAFileDoNotDecide() async throws {
        let rated = try host.id("2024/03/b.jpg")
        let read = try host.id("2024/03/c.jpg")
        try host.model.catalog?.setRating(PhotoRating(4), forPhoto: rated)
        try host.model.catalog?.recordReadRatings([
            read: FileRatingRead(
                imageToken: .stars(5), imageFailed: false
            ),
        ])
        try host.select(["2024/03/b.jpg"])
        host.model.openViewer()
        host.model.closeViewer()
        try host.select(["2024/03/c.jpg"])
        XCTAssertNil(host.model.decisionState.decisions[rated])
        XCTAssertNil(host.model.decisionState.decisions[read])
        XCTAssertEqual(try host.model.catalog?.decision(forPhoto: rated), nil)
        XCTAssertEqual(try host.model.catalog?.decision(forPhoto: read), nil)
    }

    func testAMixedGroupUndoRestoresRatingsAndDecisionsUntilALaterChange() async throws {
        let paths = ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg", "2024/04/d.jpg"]
        let ids = try paths.map { try host.id($0) }
        try host.model.catalog?.setDecision(.maybe, forPhoto: ids[1])
        try host.model.catalog?.setDecision(.keep, forPhoto: ids[2])
        try host.model.catalog?.setDecision(.reject, forPhoto: ids[3])
        await host.waitUntil {
            self.host.model.decisionState.decisions[ids[1]] == .maybe && self.host.model.decisionState.decisions[ids[3]] == .reject
        }
        try host.select(paths)
        host.model.rate(PhotoRating(3))
        await host.waitUntil {
            ids.allSatisfy { self.host.model.notes.ratings[$0]?.value == 3 }
                && self.host.model.decisionState.decisions[ids[0]] == .keep
                && self.host.model.decisionState.decisions[ids[1]] == .keep
        }
        XCTAssertEqual(host.model.decisionState.decisions[ids[2]], .keep)
        XCTAssertEqual(host.model.decisionState.decisions[ids[3]], .reject)
        XCTAssertEqual(host.model.groupActions.groupResult?.undoAvailable, true)
        XCTAssertEqual(host.model.selectedPhotoID, ids[3])

        host.model.groupActions.undoManager.undo()
        await host.waitUntil {
            ids.allSatisfy { self.host.model.notes.ratings[$0] == nil }
                && self.host.model.decisionState.decisions[ids[0]] == nil
                && self.host.model.decisionState.decisions[ids[1]] == .maybe
        }
        XCTAssertEqual(host.model.decisionState.decisions[ids[2]], .keep)
        XCTAssertEqual(host.model.decisionState.decisions[ids[3]], .reject)

        try host.select(paths)
        host.model.rate(PhotoRating(3))
        await host.waitUntil { self.host.model.decisionState.decisions[ids[0]] == .keep }
        try host.select([paths[0]])
        host.model.decide(.reject)
        await host.waitUntil { self.host.model.decisionState.decisions[ids[0]] == .reject }
        host.model.groupActions.undoManager.undo()
        XCTAssertEqual(host.model.notes.ratings[ids[1]]?.value, 3)
        XCTAssertEqual(host.model.decisionState.decisions[ids[0]], .reject)
        XCTAssertEqual(host.model.decisionState.decisions[ids[1]], .keep)
    }

    func testCatchUpCopyNamesEveryVisibleLibraryAndAnEmptyTotalDoesNotAskToKeep() {
        let counts = [
            StarKeepLibraryCount(libraryID: 1, name: "Vacances", photoCount: 1),
            StarKeepLibraryCount(libraryID: 2, name: "Studio", photoCount: 0),
        ]
        let body = StarKeepText.body(counts: counts)
        XCTAssertTrue(body.contains("passeront à Conservée"))
        XCTAssertTrue(body.contains("Vacances : 1 photo"))
        XCTAssertTrue(body.contains("Studio : 0 photo"), body)
        XCTAssertEqual(
            StarKeepText.body(counts: [StarKeepLibraryCount(libraryID: 1, name: "Vide", photoCount: 0)]),
            StarKeepText.alertEmpty
        )
        XCTAssertEqual(StarKeepText.menu, "Conserver les photos déjà étoilées…")
    }
}
