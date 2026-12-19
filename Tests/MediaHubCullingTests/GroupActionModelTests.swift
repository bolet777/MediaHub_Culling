import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Décisions groupées : cible fixée, transaction, photos non visées, aucune avance.
@MainActor
final class GroupActionModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    func testTheTargetIsFixedWhenTheSelectionChangesBeforeTheWrite() async throws {
        let paths = ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"]
        let ids = try paths.map { try host.id($0) }
        let outsider = try host.id("2024/04/d.jpg")
        try host.select(paths)
        host.model.groupActions.beforeGroupWrite = { [host] in
            host?.model.applySelection(.single(ids[0]))
        }
        host.model.setAdvanceAfterDecision(true)
        let advance = host.model.presentation.advanceAfterDecision
        host.model.decide(.reject)
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .reject } }
        XCTAssertEqual(host.model.selection, .single(ids[0]), "la sélection a bougé après la copie de la cible")
        XCTAssertNil(host.model.decisionState.decisions[outsider])
        XCTAssertEqual(host.model.presentation.advanceAfterDecision, advance)
        XCTAssertEqual(host.model.groupActions.groupResult?.text, "3 photos rejetées.")
        XCTAssertTrue(host.model.groupActions.groupResult?.undoAvailable == true)
    }

    func testAMissingPhotoIsReportedAndTheOthersAreWritten() async throws {
        let paths = ["2024/03/a.jpg", "2024/03/b.jpg", "vrac/e.jpg"]
        let ids = try paths.map { try host.id($0) }
        try host.select(paths)
        let missing = ids[1]
        host.model.groupActions.beforeGroupWrite = {
            try? TestCatalog.rawExecute("DELETE FROM src_asset WHERE id = \(missing)", at: self.host.databaseURL)
        }
        host.model.decide(.maybe)
        await host.waitUntil {
            self.host.model.decisionState.decisions[ids[0]] == .maybe && self.host.model.decisionState.decisions[ids[2]] == .maybe
        }
        XCTAssertNil(host.model.decisionState.decisions[missing])
        XCTAssertEqual(host.model.groupActions.groupResult?.text, "2 photos à revoir. 1 photo n'existe plus : ignorée.")
        let rows = try host.decisions()
        XCTAssertEqual(rows.map { $0[0] }.sorted(), [String(ids[0]), String(ids[2])].sorted())
    }

    func testAnInjectedErrorWritesNothing() async throws {
        let paths = ["vrac/e.jpg", "vrac/f.jpg", "vrac/g.jpg"]
        for path in paths {
            host.model.selectedPhotoID = try host.id(path)
            host.model.decide(.keep)
        }
        let ids = try paths.map { try host.id($0) }
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .keep } }
        let before = try host.decisions()
        try TestCatalog.rawExecute("""
            CREATE TRIGGER abort_group BEFORE UPDATE ON cull_decision
            WHEN NEW.asset_id = \(ids[1])
            BEGIN SELECT RAISE(ABORT, 'milieu'); END;
            """, at: host.databaseURL)
        try host.select(paths)
        host.model.decide(.reject)
        XCTAssertNotNil(host.model.decisionState.decisionError)
        XCTAssertTrue(host.model.decisionState.decisionError?.contains("Aucune des 3 photos n'a été modifiée.") == true)
        XCTAssertNil(host.model.groupActions.groupResult)
        XCTAssertEqual(try host.decisions(), before)
        XCTAssertEqual(host.model.selection.order, ids)
    }

    func testOnePhotoStillUsesTheSinglePathAndCanAdvance() async throws {
        host.model.setAdvanceAfterDecision(true)
        let shown = host.model.displayedPhotos.map(\.id)
        host.model.selectedPhotoID = shown[0]
        host.model.decide(.keep)
        await host.waitUntil { self.host.model.decisionState.decisions[shown[0]] == .keep }
        XCTAssertEqual(host.model.selectedPhotoID, shown[1])
        XCTAssertEqual(host.model.selectionCount, 1)
        XCTAssertNil(host.model.groupActions.groupResult)
    }

    func testMixedStateNamesTheCountsAndNoButtonIsUniform() async throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.selectedPhotoID = try host.id("2024/03/a.jpg")
        host.model.decide(.keep)
        host.model.selectedPhotoID = try host.id("2024/03/b.jpg")
        host.model.decide(.keep)
        host.model.selectedPhotoID = try host.id("2024/03/c.jpg")
        host.model.decide(.maybe)
        let seeded = try ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"].map { try host.id($0) }
        await host.waitUntil {
            self.host.model.decisionState.decisions[seeded[0]] == .keep && self.host.model.decisionState.decisions[seeded[1]] == .keep
                && self.host.model.decisionState.decisions[seeded[2]] == .maybe
        }
        let paths = ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg", "2024/04/d.jpg", "vrac/e.jpg", "vrac/f.jpg"]
        try host.select(paths)
        let ids = try paths.map { try host.id($0) }
        let summary = GroupDecisionSummary.make(ids: ids, decisions: host.model.decisionState.decisions)
        XCTAssertFalse(summary.isUniform)
        XCTAssertEqual(
            GroupActionText.groupState(summary),
            "Décisions variées : conservées 2 · à revoir 1 · sans décision 3"
        )
    }

    func testClearRemovesOnlyTheTargetedDecisions() async throws {
        let keep = try host.id("vrac/h.jpg")
        host.model.selectedPhotoID = keep
        host.model.decide(.keep)
        let paths = ["2024/03/a.jpg", "2024/03/b.jpg"]
        for path in paths {
            host.model.selectedPhotoID = try host.id(path)
            host.model.decide(.reject)
        }
        let ids = try paths.map { try host.id($0) }
        await host.waitUntil { self.host.model.decisionState.decisions[keep] == .keep && ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .reject } }
        let members = try host.members()
        try host.select(paths)
        host.model.decide(.clear)
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == nil } }
        XCTAssertEqual(host.model.decisionState.decisions[keep], .keep)
        XCTAssertEqual(try host.members(), members)
        XCTAssertEqual(host.model.groupActions.groupResult?.text, "Décision retirée de 2 photos.")
    }
}
