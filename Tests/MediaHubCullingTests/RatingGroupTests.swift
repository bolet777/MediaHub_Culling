import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class RatingGroupTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    func testAMixedGroupBecomesUniformAndUndoRefusesALaterChange() async throws {
        let paths = ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"]
        let ids = try paths.map { try host.id($0) }
        try host.select([paths[0]])
        host.model.rate(PhotoRating(4))
        try host.select([paths[1]])
        host.model.rate(PhotoRating(1))
        await host.waitUntil {
            self.host.model.notes.ratings[ids[0]]?.value == 4 && self.host.model.notes.ratings[ids[1]]?.value == 1
        }
        try host.select(paths)
        let summary = GroupRatingSummary.make(ids: ids, ratings: host.model.notes.ratings)
        XCTAssertEqual(
            CoreModelL10n.groupRatingMixedPhrase(try XCTUnwrap(summary.mixedPhraseSegments)),
            "Notes variées : 4 étoiles : 1 · 1 étoile : 1 · sans note : 1"
        )
        host.model.rate(PhotoRating(3))
        await host.waitUntil { ids.allSatisfy { self.host.model.notes.ratings[$0]?.value == 3 } }
        XCTAssertEqual(host.model.groupActions.groupResult?.undoAvailable, true)
        XCTAssertEqual(host.model.selection.ids, Set(ids))
        host.model.groupActions.undoManager.undo()
        await host.waitUntil {
            self.host.model.notes.ratings[ids[0]]?.value == 4 && self.host.model.notes.ratings[ids[1]]?.value == 1
                && self.host.model.notes.ratings[ids[2]] == nil
        }

        try host.select(paths)
        host.model.rate(PhotoRating(3))
        await host.waitUntil { ids.allSatisfy { self.host.model.notes.ratings[$0]?.value == 3 } }
        try host.select([paths[2]])
        host.model.rate(PhotoRating(5))
        await host.waitUntil { self.host.model.notes.ratings[ids[2]]?.value == 5 }
        XCTAssertNotEqual(host.model.groupActions.groupResult?.undoAvailable, true)
        host.model.groupActions.undoManager.undo()
        XCTAssertEqual(host.model.notes.ratings[ids[0]]?.value, 3)
        XCTAssertEqual(host.model.notes.ratings[ids[1]]?.value, 3)
        XCTAssertEqual(host.model.notes.ratings[ids[2]]?.value, 5)
    }

    func testALaterDecisionAlsoBlocksTheRatingUndo() async throws {
        let paths = ["vrac/e.jpg", "vrac/f.jpg"]
        let ids = try paths.map { try host.id($0) }
        try host.select(paths)
        host.model.rate(PhotoRating(2))
        await host.waitUntil { ids.allSatisfy { self.host.model.notes.ratings[$0]?.value == 2 } }
        try host.select([paths[0]])
        host.model.decide(.keep)
        await host.waitUntil { self.host.model.decisionState.decisions[ids[0]] == .keep }
        host.model.groupActions.undoManager.undo()
        XCTAssertEqual(host.model.notes.ratings[ids[0]]?.value, 2)
        XCTAssertEqual(host.model.notes.ratings[ids[1]]?.value, 2)
        XCTAssertEqual(host.model.decisionState.decisions[ids[0]], .keep)
    }
}
