import AppKit
@testable import MediaHubCulling
import XCTest

/// Slice 064 : le gardien de l'ancre, sans grille. Un hôte factice fournit l'ancre lue et la disposition.
@MainActor
private final class FakeScrollHost: GridScrollHost {
    var isLaidOut = true
    var layoutSignature = GridLayoutSignature(width: 800, columns: 4, showsFileNames: true)
    var visibleAnchor: GridScrollAnchor?
    var restored: [GridScrollAnchor?] = []
    var duringRestore: (() -> Void)?

    func readScrollAnchor() -> GridScrollAnchor? { isLaidOut ? visibleAnchor : nil }

    func restoreScroll(to anchor: GridScrollAnchor?) {
        restored.append(anchor)
        duringRestore?()
    }
}

@MainActor
final class GridScrollKeeperTests: XCTestCase {
    private var host: FakeScrollHost!
    private var keeper: GridScrollKeeper!

    override func setUp() async throws {
        host = FakeScrollHost()
        keeper = GridScrollKeeper()
        keeper.host = host
    }

    func testCaptureWaitsForTheGridToHaveASize() {
        host.isLaidOut = false
        host.visibleAnchor = .topRow(itemIndex: 8, offsetInRow: 3)
        keeper.capture()
        XCTAssertNil(keeper.anchor)

        host.isLaidOut = true
        keeper.capture()
        XCTAssertEqual(keeper.anchor, .topRow(itemIndex: 8, offsetInRow: 3))
    }

    func testATransitionFreezesTheAnchorReadAtItsStartUntilRestored() {
        host.visibleAnchor = .topRow(itemIndex: 40, offsetInRow: 10)
        keeper.capture()
        keeper.recordStabilizedLayout()

        keeper.beginWidthTransition()
        host.visibleAnchor = .topRow(itemIndex: 0, offsetInRow: 0)  // reclamp AppKit
        host.layoutSignature.width = 600
        host.layoutSignature.columns = 3
        keeper.capture()
        XCTAssertEqual(keeper.anchor, .topRow(itemIndex: 40, offsetInRow: 10), "le reclamp n'écrase pas l'ancre")
        XCTAssertTrue(keeper.isTransitionPending)

        host.visibleAnchor = .topRow(itemIndex: 40, offsetInRow: 2)  // après restauration
        keeper.finishWidthRestore()
        XCTAssertEqual(host.restored, [.topRow(itemIndex: 40, offsetInRow: 10)])
        XCTAssertFalse(keeper.isTransitionPending, "disposition stabilisée à la nouvelle largeur")
        XCTAssertEqual(keeper.anchor, .topRow(itemIndex: 40, offsetInRow: 2), "la capture reprend après")
    }

    func testASecondStartDuringATransitionKeepsTheFirstAnchor() {
        host.visibleAnchor = .topRow(itemIndex: 12, offsetInRow: 0)
        keeper.beginWidthTransition()
        host.visibleAnchor = .topRow(itemIndex: 3, offsetInRow: 0)
        keeper.beginWidthTransition()
        keeper.finishWidthRestore()
        XCTAssertEqual(host.restored, [.topRow(itemIndex: 12, offsetInRow: 0)])
    }

    func testATransitionWithoutAnyAnchorNeverLeavesTheCaptureFrozen() {
        host.visibleAnchor = nil
        keeper.beginWidthTransition()
        XCTAssertFalse(keeper.hasAnchorToRestore)
        keeper.abandonIfNothingToRestore()
        XCTAssertFalse(keeper.needsWidthRestore)
        XCTAssertTrue(keeper.hasStabilizedLayout)

        host.visibleAnchor = .primaryCentered(itemIndex: 5)
        keeper.capture()
        XCTAssertEqual(keeper.anchor, .primaryCentered(itemIndex: 5))
        XCTAssertTrue(host.restored.isEmpty)
    }

    func testAbandonDoesNothingWhileAnAnchorRemains() {
        host.visibleAnchor = .topRow(itemIndex: 7, offsetInRow: 1)
        keeper.beginWidthTransition()
        keeper.abandonIfNothingToRestore()
        XCTAssertTrue(keeper.needsWidthRestore)
    }

    func testAPrimaryRevealedDuringATransitionWinsOverTheFrozenAnchor() {
        host.visibleAnchor = .topRow(itemIndex: 30, offsetInRow: 0)
        keeper.beginWidthTransition()
        keeper.primaryRevealed(at: 77, duringTransition: true)
        XCTAssertEqual(keeper.anchor, .primaryCentered(itemIndex: 77))
        keeper.finishWidthRestore()
        XCTAssertEqual(host.restored, [.primaryCentered(itemIndex: 77)])
    }

    func testAPrimaryRevealedOutsideATransitionLeavesNoFrozenAnchor() {
        keeper.primaryRevealed(at: 9, duringTransition: false)
        XCTAssertEqual(keeper.anchor, .primaryCentered(itemIndex: 9))
        XCTAssertFalse(keeper.needsWidthRestore)
    }

    func testLayoutDifferenceUsesTheHalfPointToleranceColumnsAndNames() {
        XCTAssertFalse(keeper.layoutDiffersFromStabilized, "rien de stabilisé : pas de différence")
        keeper.recordStabilizedLayout()
        host.layoutSignature.width += 0.4
        XCTAssertFalse(keeper.layoutDiffersFromStabilized)
        host.layoutSignature.width += 1
        XCTAssertTrue(keeper.layoutDiffersFromStabilized)
        keeper.recordStabilizedLayout()
        host.layoutSignature.columns = 5
        XCTAssertTrue(keeper.layoutDiffersFromStabilized)
        host.layoutSignature.columns = 4
        host.layoutSignature.showsFileNames = false
        XCTAssertTrue(keeper.layoutDiffersFromStabilized)
    }

    func testTheRestorationIsNotReentrantAndDoesNotCapture() {
        host.visibleAnchor = .topRow(itemIndex: 20, offsetInRow: 4)
        keeper.capture()
        keeper.beginWidthTransition()
        host.duringRestore = { [unowned self] in
            XCTAssertTrue(keeper.isRestoring)
            host.visibleAnchor = .topRow(itemIndex: 0, offsetInRow: 0)
            keeper.capture()
            keeper.finishWidthRestore()
            XCTAssertEqual(keeper.anchor, .topRow(itemIndex: 20, offsetInRow: 4))
            host.visibleAnchor = .topRow(itemIndex: 20, offsetInRow: 4)
        }
        keeper.finishWidthRestore()
        XCTAssertEqual(host.restored.count, 1)
        XCTAssertFalse(keeper.isRestoring)
    }
}
