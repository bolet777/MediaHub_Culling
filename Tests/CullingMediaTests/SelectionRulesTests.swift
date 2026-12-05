import CullingMedia
import XCTest

/// Slice 011 : règles pures de la sélection. La table est écrite à la main ;
/// les 500 séquences comparent à un second calcul, indépendant, et vérifient S1 à S4.
final class SelectionRulesTests: XCTestCase {
    private let grid = [Int64](1...8)

    func testClickReplacesTheSelectionAndBecomesTheAnchor() {
        let next = SelectionRules.apply(.click(4), to: SelectionState(order: [1, 2], anchor: 1), displayed: grid)
        XCTAssertEqual(next, SelectionState(order: [4], anchor: 4))
    }

    func testCommandClickAddsThenRemovesAndTheAnchorFollowsThePrimary() {
        let added = SelectionRules.apply(.command(4), to: .single(1), displayed: grid)
        XCTAssertEqual(added, SelectionState(order: [1, 4], anchor: 4))
        XCTAssertEqual(added.primary, 4)
        let removed = SelectionRules.apply(.command(4), to: added, displayed: grid)
        XCTAssertEqual(removed, SelectionState(order: [1], anchor: 1))
        let emptied = SelectionRules.apply(.command(1), to: removed, displayed: grid)
        XCTAssertEqual(emptied, .empty)
        XCTAssertNil(emptied.primary)
        XCTAssertNil(emptied.anchor)
    }

    func testShiftReplacesWithTheRangeInBothDirectionsAndOnAFilteredGrid() {
        let forward = SelectionRules.apply(.shift(6), to: .single(3), displayed: grid)
        XCTAssertEqual(forward.order, [3, 4, 5, 6])
        XCTAssertEqual(forward.anchor, 3)
        XCTAssertEqual(forward.primary, 6)
        let backward = SelectionRules.apply(.shift(1), to: SelectionState(order: [6], anchor: 6), displayed: grid)
        XCTAssertEqual(backward.order, [2, 3, 4, 5, 6, 1])
        XCTAssertEqual(backward.anchor, 6)
        XCTAssertEqual(backward.primary, 1)
        let filtered = [Int64](arrayLiteral: 1, 3, 5, 7)
        let onFilter = SelectionRules.apply(.shift(7), to: .single(3), displayed: filtered)
        XCTAssertEqual(onFilter.order, [3, 5, 7])
        XCTAssertEqual(onFilter.anchor, 3)
    }

    func testCommandShiftAddsTheRangeWithoutDroppingPhotosOutsideIt() {
        let start = SelectionState(order: [1, 8], anchor: 1)
        let next = SelectionRules.apply(.commandShift(4), to: start, displayed: grid)
        XCTAssertEqual(next.order, [8, 1, 2, 3, 4])
        XCTAssertEqual(next.anchor, 1)
        XCTAssertEqual(next.primary, 4)
        XCTAssertEqual(next.ids, [8, 1, 2, 3, 4])
    }

    func testShiftWithoutAValidAnchorBehavesAsAClick() {
        XCTAssertEqual(SelectionRules.apply(.shift(4), to: .empty, displayed: grid), .single(4))
        let anchorGone = SelectionState(order: [2], anchor: 9)
        XCTAssertEqual(SelectionRules.apply(.commandShift(4), to: anchorGone, displayed: grid), .single(4))
    }

    func testAnIdentifierOutsideTheGridIsIgnored() {
        let state = SelectionState(order: [2, 5], anchor: 2)
        XCTAssertEqual(SelectionRules.apply(.click(99), to: state, displayed: grid), state)
        XCTAssertEqual(SelectionRules.apply(.command(99), to: state, displayed: grid), state)
        XCTAssertEqual(SelectionRules.apply(.shift(99), to: state, displayed: grid), state)
    }

    func testEmptyAreaClearsUnlessCommandOrShiftIsHeld() {
        let state = SelectionState(order: [2, 5], anchor: 2)
        XCTAssertEqual(SelectionRules.apply(.emptyArea(commandOrShiftHeld: false), to: state, displayed: grid), .empty)
        XCTAssertEqual(SelectionRules.apply(.emptyArea(commandOrShiftHeld: true), to: state, displayed: grid), state)
    }

    func testSelectAllKeepsThePrimaryMovesItLastAndUsesTheFirstPhotoOtherwise() {
        let kept = SelectionRules.apply(.selectAll, to: .single(3), displayed: grid)
        XCTAssertEqual(kept.order, [1, 2, 4, 5, 6, 7, 8, 3])
        XCTAssertEqual(kept.anchor, 3)
        XCTAssertEqual(kept.primary, 3)
        let fromEmpty = SelectionRules.apply(.selectAll, to: .empty, displayed: grid)
        XCTAssertEqual(fromEmpty.primary, 1)
        XCTAssertEqual(fromEmpty.order, [2, 3, 4, 5, 6, 7, 8, 1])
        XCTAssertEqual(SelectionRules.apply(.selectAll, to: .single(3), displayed: []), .empty)
        let hidden = SelectionRules.apply(
            .selectAll, to: SelectionState(order: [99, 3], anchor: 99), displayed: grid
        )
        XCTAssertEqual(hidden.ids, Set(grid))
        XCTAssertFalse(hidden.ids.contains(99))
        XCTAssertEqual(hidden.primary, 3)
        XCTAssertEqual(hidden.anchor, 3)
    }

    func testEscapeAndCollapseReduceToThePrimary() {
        let state = SelectionState(order: [2, 5, 7], anchor: 2)
        XCTAssertEqual(SelectionRules.apply(.escape, to: state, displayed: grid), .single(7))
        XCTAssertEqual(SelectionRules.apply(.collapse, to: state, displayed: grid), .single(7))
        XCTAssertEqual(SelectionRules.apply(.escape, to: .empty, displayed: grid), .empty)
    }

    func testViewChangeKeepsOnlyThePrimaryAndRefreshNeverAdds() {
        let state = SelectionState(order: [1, 4, 6], anchor: 1)
        XCTAssertEqual(SelectionRules.afterViewChange(state, displayed: [6, 7]), .single(6))
        XCTAssertEqual(SelectionRules.afterViewChange(state, displayed: [2, 3]), .empty)
        let refreshed = SelectionRules.afterRefresh(state, displayed: [4, 9])
        XCTAssertEqual(refreshed, SelectionState(order: [4], anchor: 4))
        XCTAssertFalse(refreshed.ids.contains(9))
        let anchorStays = SelectionRules.afterRefresh(state, displayed: [1, 6, 8])
        XCTAssertEqual(anchorStays.order, [1, 6])
        XCTAssertEqual(anchorStays.anchor, 1)
        XCTAssertEqual(anchorStays.primary, 6)
    }

    func testTheTargetFollowsTheGridOrder() {
        let state = SelectionState(order: [7, 2, 5], anchor: 7)
        XCTAssertEqual(SelectionRules.target(state, displayed: grid), [2, 5, 7])
    }

    func testFiveHundredRandomSequencesMatchTheReferenceAndTheInvariants() {
        var rng = SplitMix(seed: 11)
        var displayed = [Int64](1...24)
        var state = SelectionState.empty
        var reference = ReferenceSelection.empty
        for step in 0..<500 {
            if rng.next() % 7 == 0 {
                let keep = rng.next() % 5 + 1
                displayed = (1...24).filter { $0 % Int64(keep) == 0 }
                if displayed.isEmpty { displayed = [1] }
                if rng.next() % 2 == 0 {
                    state = SelectionRules.afterViewChange(state, displayed: displayed)
                    reference = reference.afterViewChange(displayed)
                } else {
                    state = SelectionRules.afterRefresh(state, displayed: displayed)
                    reference = reference.afterRefresh(displayed)
                }
            }
            let id = Int64(rng.next() % 28)
            let gesture = gesture(rng.next() % 8, id: id == 0 ? 1 : id)
            state = SelectionRules.apply(gesture, to: state, displayed: displayed)
            reference = reference.apply(gesture, displayed: displayed)
            XCTAssertEqual(state.order, reference.order, "pas \(step)")
            XCTAssertEqual(state.anchor, reference.anchor, "pas \(step)")
            assertInvariants(state, displayed: displayed)
        }
    }

    private func gesture(_ code: Int, id: Int64) -> SelectionGesture {
        switch code {
        case 0: return .click(id)
        case 1: return .command(id)
        case 2: return .shift(id)
        case 3: return .commandShift(id)
        case 4: return .emptyArea(commandOrShiftHeld: false)
        case 5: return .emptyArea(commandOrShiftHeld: true)
        case 6: return .selectAll
        default: return .escape
        }
    }

    private func assertInvariants(_ state: SelectionState, displayed: [Int64]) {
        let visible = Set(displayed)
        XCTAssertTrue(state.ids.isSubset(of: visible))
        XCTAssertEqual(state.primary, state.order.last)
        XCTAssertEqual(state.count == 0, state.primary == nil)
        if state.order.isEmpty {
            XCTAssertNil(state.anchor)
        } else {
            XCTAssertEqual(state.anchor.map { state.ids.contains($0) }, true)
        }
        XCTAssertEqual(state.order.count, Set(state.order).count)
    }
}

/// Second calcul, écrit à part : plages par indices, pas par les fonctions de production.
private struct ReferenceSelection: Equatable {
    var order: [Int64]
    var anchor: Int64?
    static let empty = ReferenceSelection(order: [], anchor: nil)
    var ids: Set<Int64> { Set(order) }

    func apply(_ gesture: SelectionGesture, displayed: [Int64]) -> ReferenceSelection {
        switch gesture {
        case let .click(id):
            return displayed.contains(id) ? ReferenceSelection(order: [id], anchor: id) : self
        case let .command(id):
            guard displayed.contains(id) else { return self }
            if ids.contains(id) {
                let order = order.filter { $0 != id }
                return ReferenceSelection(order: order, anchor: order.last)
            }
            return ReferenceSelection(order: order + [id], anchor: id)
        case let .shift(id):
            return range(id, displayed: displayed, adding: false)
        case let .commandShift(id):
            return range(id, displayed: displayed, adding: true)
        case let .emptyArea(held):
            return held ? self : .empty
        case .selectAll:
            guard let first = displayed.first else { return .empty }
            let primary = order.last.flatMap { displayed.contains($0) ? $0 : nil } ?? first
            return ReferenceSelection(order: displayed.filter { $0 != primary } + [primary], anchor: primary)
        case .escape, .collapse:
            guard let primary = order.last else { return self }
            return ReferenceSelection(order: [primary], anchor: primary)
        }
    }

    func afterViewChange(_ displayed: [Int64]) -> ReferenceSelection {
        guard let primary = order.last, displayed.contains(primary) else { return .empty }
        return ReferenceSelection(order: [primary], anchor: primary)
    }

    func afterRefresh(_ displayed: [Int64]) -> ReferenceSelection {
        let visible = Set(displayed)
        let order = order.filter { visible.contains($0) }
        guard let last = order.last else { return .empty }
        let anchor = anchor.flatMap { order.contains($0) ? $0 : last }
        return ReferenceSelection(order: order, anchor: anchor)
    }

    private func range(_ id: Int64, displayed: [Int64], adding: Bool) -> ReferenceSelection {
        guard displayed.contains(id) else { return self }
        guard let anchor, ids.contains(anchor), let start = displayed.firstIndex(of: anchor),
              let end = displayed.firstIndex(of: id) else {
            return ReferenceSelection(order: [id], anchor: id)
        }
        var slice: [Int64] = []
        var index = min(start, end)
        while index <= max(start, end) {
            if displayed[index] != id { slice.append(displayed[index]) }
            index += 1
        }
        slice.append(id)
        if adding {
            let covered = Set(slice)
            return ReferenceSelection(order: order.filter { !covered.contains($0) } + slice, anchor: anchor)
        }
        return ReferenceSelection(order: slice, anchor: anchor)
    }
}

private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Int {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        return Int(z % 10_000)
    }
}
