import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Vue agrandie, comparaison et vues : une décision ne vise jamais une ancienne sélection multiple.
@MainActor
final class SelectionTransitionTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    func testSpaceAndCompareReduceOrIgnoreAGroup() throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg", "2024/04/d.jpg", "vrac/e.jpg"])
        let primary = try host.id("vrac/e.jpg")
        let mark = host.model.viewerSession.compareMark
        host.model.markOrCompare()
        XCTAssertEqual(host.model.viewerSession.compareMark, mark)
        XCTAssertFalse(host.model.viewerSession.isComparing)
        XCTAssertEqual(host.model.selectionCount, 5)
        host.model.openViewer()
        XCTAssertTrue(host.model.viewerSession.isViewerOpen)
        XCTAssertEqual(host.model.selection, .single(primary))
        XCTAssertEqual(host.model.selectedPhotoID, primary)
        host.model.closeViewer()
        XCTAssertEqual(host.model.selection, .single(primary))

        host.model.markOrCompare()
        XCTAssertEqual(host.model.viewerSession.compareMark, primary)
        host.model.selectedPhotoID = try host.id("2024/03/a.jpg")
        host.model.markOrCompare()
        XCTAssertTrue(host.model.viewerSession.isComparing)
        XCTAssertEqual(host.model.selectionCount, 1)
    }

    func testADecisionDuringComparisonNeverHitsTheOldGroup() async throws {
        let left = try host.id("2024/03/a.jpg")
        let right = try host.id("2024/03/b.jpg")
        let other = try host.id("2024/03/c.jpg")
        host.model.selectedPhotoID = left
        host.model.markOrCompare()
        host.model.selectedPhotoID = right
        host.model.markOrCompare()
        XCTAssertTrue(host.model.viewerSession.isComparing)
        host.model.applySelection(SelectionState(order: [other, left, right], anchor: other))
        XCTAssertEqual(host.model.selectionCount, 3)
        XCTAssertTrue(host.model.viewerSession.isComparing)
        host.model.decide(.reject)
        await host.waitUntil { self.host.model.decisionState.decisions[right] == .reject }
        XCTAssertNil(host.model.decisionState.decisions[left])
        XCTAssertNil(host.model.decisionState.decisions[other])
        XCTAssertEqual(host.model.selectionCount, 3, "la décision de comparaison ne réduit pas l'ancienne sélection")
    }

    func testAFilteredActionWritesOnlyTheVisiblePrimary() async throws {
        try host.select(["vrac/e.jpg", "2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertEqual(host.model.selectionCount, 1)
        let primary = try XCTUnwrap(host.model.selectedPhotoID)
        host.model.decide(.keep)
        await host.waitUntil { self.host.model.decisionState.decisions[primary] == .keep }
        XCTAssertNil(host.model.decisionState.decisions[try host.id("vrac/e.jpg")])
        XCTAssertEqual(try host.decisions().count, 1)
    }

    func testTheResultSurvivesAViewChangeAndUndoKeepsItsTarget() async throws {
        let ids = try ["2024/03/a.jpg", "2024/03/b.jpg", "vrac/e.jpg"].map { try host.id($0) }
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "vrac/e.jpg"])
        host.model.decide(.maybe)
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .maybe } }
        let message = host.model.groupActions.groupResult
        host.model.selectPeriod(.month(year: 2024, month: 4))
        XCTAssertEqual(host.model.groupActions.groupResult, message)
        XCTAssertTrue(host.model.groupActions.undoManager.canUndo)
        host.model.groupActions.undoManager.undo()
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == nil } }
        XCTAssertNil(host.model.decisionState.decisions[try host.id("2024/04/d.jpg")])
    }

    func testHiddenPhotosAreNeverWritten() async throws {
        let hidden = try host.id("vrac/h.jpg")
        host.model.selectedPhotoID = hidden
        host.model.decide(.keep)
        await host.waitUntil { self.host.model.decisionState.decisions[hidden] == .keep }
        try host.select(["vrac/h.jpg", "2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.selectPeriod(.month(year: 2024, month: 3))
        let visible = try host.id("2024/03/b.jpg")
        XCTAssertEqual(host.model.selection, .single(visible))
        host.model.decide(.reject)
        await host.waitUntil { self.host.model.decisionState.decisions[visible] == .reject }
        XCTAssertEqual(host.model.decisionState.decisions[hidden], .keep)
        XCTAssertNil(host.model.decisionState.decisions[try host.id("2024/03/a.jpg")])
    }
}
