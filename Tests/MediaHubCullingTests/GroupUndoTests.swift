import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Annulation d'une décision groupée : restauration exacte, un niveau, cible fixe, bouton explicite.
@MainActor
final class GroupUndoTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    func testUndoRestoresPreviousDecisionsIncludingNone() async throws {
        let keep = try host.id("2024/03/a.jpg")
        let none = try host.id("2024/03/b.jpg")
        let maybe = try host.id("2024/03/c.jpg")
        host.model.selectedPhotoID = keep
        host.model.decide(.keep)
        host.model.selectedPhotoID = maybe
        host.model.decide(.maybe)
        await host.waitUntil { self.host.model.decisionState.decisions[keep] == .keep && self.host.model.decisionState.decisions[maybe] == .maybe }
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        host.model.decide(.reject)
        await host.waitUntil { [keep, none, maybe].allSatisfy { self.host.model.decisionState.decisions[$0] == .reject } }
        XCTAssertEqual(host.model.groupActions.undoManager.undoActionName, "Rejeter 3 photos")
        host.model.groupActions.undoManager.undo()
        await host.waitUntil {
            self.host.model.decisionState.decisions[keep] == .keep && self.host.model.decisionState.decisions[maybe] == .maybe
                && self.host.model.decisionState.decisions[none] == nil
        }
        XCTAssertFalse(host.model.groupActions.undoManager.canUndo, "un seul niveau")
        XCTAssertEqual(host.model.groupActions.groupResult?.undoAvailable, false)
    }

    func testALaterDecisionExpiresUndoWithoutWritingTheOldStates() async throws {
        let paths = ["vrac/e.jpg", "vrac/f.jpg"]
        let ids = try paths.map { try host.id($0) }
        try host.select(paths)
        host.model.decide(.reject)
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .reject } }
        let other = try host.id("vrac/g.jpg")
        host.model.selectedPhotoID = other
        host.model.decide(.keep)
        await host.waitUntil { self.host.model.decisionState.decisions[other] == .keep }
        XCTAssertFalse(host.model.groupActions.undoManager.canUndo)
        host.model.groupActions.undoManager.undo()
        XCTAssertEqual(host.model.decisionState.decisions[ids[0]], .reject)
        XCTAssertEqual(host.model.decisionState.decisions[ids[1]], .reject)
        XCTAssertEqual(host.model.decisionState.decisions[other], .keep)
    }

    func testANewSelectionDoesNotChangeTheUndoTarget() async throws {
        let first = try ["2024/03/a.jpg", "2024/03/b.jpg"].map { try host.id($0) }
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.decide(.maybe)
        await host.waitUntil { first.allSatisfy { self.host.model.decisionState.decisions[$0] == .maybe } }
        let second = try host.id("vrac/h.jpg")
        host.model.selectedPhotoID = second
        host.model.decide(.reject)
        await host.waitUntil { self.host.model.decisionState.decisions[second] == .reject }
        try host.select(["2024/04/d.jpg", "vrac/e.jpg"])
        let later = try ["2024/04/d.jpg", "vrac/e.jpg"].map { try host.id($0) }
        host.model.decide(.keep)
        await host.waitUntil { later.allSatisfy { self.host.model.decisionState.decisions[$0] == .keep } }
        try host.select(["vrac/f.jpg", "vrac/g.jpg"])
        host.model.groupActions.undoManager.undo()
        await host.waitUntil { later.allSatisfy { self.host.model.decisionState.decisions[$0] == nil } }
        XCTAssertNil(host.model.decisionState.decisions[try host.id("vrac/f.jpg")])
        XCTAssertEqual(host.model.decisionState.decisions[second], .reject)
        XCTAssertEqual(host.model.selection.order.last, try host.id("vrac/g.jpg"))
    }

    func testDismissAndLibraryChangeExpireUndo() async throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.decide(.reject)
        let ids = try ["2024/03/a.jpg", "2024/03/b.jpg"].map { try host.id($0) }
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .reject } }
        host.model.dismissGroupResult()
        XCTAssertNil(host.model.groupActions.groupResult)
        XCTAssertFalse(host.model.groupActions.undoManager.canUndo)
        host.model.groupActions.undoManager.undo()
        XCTAssertEqual(host.model.decisionState.decisions[ids[0]], .reject)

        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        host.model.decide(.keep)
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .keep } }
        let library = try XCTUnwrap(host.model.selectedLibraryID)
        await host.model.add(folder: host.other.root)
        await host.waitUntil { self.host.model.selectedLibraryID != library }
        XCTAssertNil(host.model.groupActions.groupResult)
        XCTAssertFalse(host.model.groupActions.undoManager.canUndo)
    }

    func testTheGridUsesTheModelUndoManagerAndATextFieldDoesNot() async throws {
        try host.select(["2024/03/a.jpg", "2024/03/c.jpg"])
        host.model.decide(.reject)
        let ids = try ["2024/03/a.jpg", "2024/03/c.jpg"].map { try host.id($0) }
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == .reject } }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        defer { window.orderOut(nil) }
        let grid = PhotoGridView(frame: window.contentRect(forFrameRect: window.frame))
        grid.collectionView.groupUndoManager = host.model.groupActions.undoManager
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        XCTAssertTrue(window.makeFirstResponder(grid.collectionView))
        XCTAssertTrue(grid.collectionView.undoManager === host.model.groupActions.undoManager)
        XCTAssertFalse(window.undoManager === host.model.groupActions.undoManager)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 80, height: 22))
        window.contentView?.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        field.undoManager?.undo()
        XCTAssertEqual(host.model.decisionState.decisions[ids[0]], .reject, "⌘Z du champ ne restaure pas le groupe")
        grid.collectionView.undoManager?.undo()
        await host.waitUntil { ids.allSatisfy { self.host.model.decisionState.decisions[$0] == nil } }
    }
}
