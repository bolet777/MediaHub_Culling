import CullingMedia
import XCTest

/// Slice 010 (T005) : les règles pures de la comparaison, sans fenêtre : l'effet de `C`, la voisine qui **saute**
/// l'autre photo, la règle de sélection extérieure et l'invariant C1 (jamais la même photo dans les deux volets).
final class ComparePairRulesTests: XCTestCase {
    // MARK: C

    func testCWithoutAMarkMarksTheSelectedPhoto() {
        XCTAssertEqual(ComparePairRules.markAction(mark: nil, selected: 7), .mark(7))
    }

    func testCOnTheMarkedPhotoRemovesTheMarkAndNeverComparesAPhotoWithItself() {
        XCTAssertEqual(ComparePairRules.markAction(mark: 7, selected: 7), .unmark)
    }

    func testCOnAnotherPhotoOpensWithTheMarkedPhotoOnTheLeftAndTheSelectedOneOnTheRight() {
        XCTAssertEqual(ComparePairRules.markAction(mark: 3, selected: 9), .open(left: 3, right: 9))
    }

    // MARK: Voisine

    func testTheNeighbourSkipsTheOtherPhoto() {
        let grid: [Int64] = [1, 2, 3, 4, 5]
        // Active 2, autre 3 : la suivante saute 3.
        XCTAssertEqual(ComparePairRules.neighbour(of: 2, other: 3, in: grid, step: 1), 4)
        // Active 4, autre 3 : la précédente saute 3.
        XCTAssertEqual(ComparePairRules.neighbour(of: 4, other: 3, in: grid, step: -1), 2)
        // L'autre photo n'est pas voisine : voisine directe.
        XCTAssertEqual(ComparePairRules.neighbour(of: 2, other: 5, in: grid, step: 1), 3)
        XCTAssertEqual(ComparePairRules.neighbour(of: 2, other: 5, in: grid, step: -1), 1)
    }

    func testTheNeighbourStopsAtTheEndsAndDoesNotWrap() {
        let grid: [Int64] = [1, 2, 3]
        XCTAssertNil(ComparePairRules.neighbour(of: 1, other: 3, in: grid, step: -1), "début de la grille")
        XCTAssertNil(ComparePairRules.neighbour(of: 3, other: 1, in: grid, step: 1), "fin de la grille")
        // L'autre photo est au bord : la suivante la saute puis s'arrête.
        XCTAssertNil(ComparePairRules.neighbour(of: 2, other: 3, in: grid, step: 1), "il ne reste que l'autre photo")
        XCTAssertNil(ComparePairRules.neighbour(of: 2, other: 1, in: grid, step: -1))
    }

    func testWithNoOtherPhotoAvailableTheNeighbourIsNilAndNeverDuplicatesTheOtherPane() {
        XCTAssertNil(ComparePairRules.neighbour(of: 1, other: 2, in: [1, 2], step: 1), "deux photos seulement")
        XCTAssertNil(ComparePairRules.neighbour(of: 2, other: 1, in: [1, 2], step: -1))
        XCTAssertNil(ComparePairRules.neighbour(of: 1, other: 2, in: [1], step: 1), "une seule photo affichée")
        XCTAssertNil(ComparePairRules.neighbour(of: 1, other: 2, in: [], step: 1), "grille vide")
    }

    func testTheNeighbourIsNilWhenTheActivePhotoIsNotInTheGridOrTheStepIsZeroOrBothAreTheSamePhoto() {
        XCTAssertNil(ComparePairRules.neighbour(of: 99, other: 2, in: [1, 2, 3], step: 1), "photo active absente de la grille")
        XCTAssertNil(ComparePairRules.neighbour(of: 1, other: 2, in: [1, 2, 3], step: 0))
        XCTAssertNil(ComparePairRules.neighbour(of: 1, other: 1, in: [1, 2, 3], step: 1), "C1 : jamais deux fois la même photo")
    }

    func testTheOtherPhotoMayBeAbsentFromTheGridWithoutChangingTheNeighbour() {
        XCTAssertEqual(ComparePairRules.neighbour(of: 2, other: 99, in: [1, 2, 3], step: 1), 3)
        XCTAssertEqual(ComparePairRules.neighbour(of: 2, other: 99, in: [1, 2, 3], step: -1), 1)
    }

    // MARK: Sélection extérieure

    func testAnExternalSelectionOfTheActivePhotoChangesNothing() {
        XCTAssertEqual(ComparePairRules.afterExternalSelection(newID: 9, left: 3, right: 9, active: .right), .none)
        XCTAssertEqual(ComparePairRules.afterExternalSelection(newID: 3, left: 3, right: 9, active: .left), .none)
    }

    func testAnExternalSelectionOfTheInactivePhotoActivatesItsPane() {
        XCTAssertEqual(ComparePairRules.afterExternalSelection(newID: 3, left: 3, right: 9, active: .right), .activate(.left))
        XCTAssertEqual(ComparePairRules.afterExternalSelection(newID: 9, left: 3, right: 9, active: .left), .activate(.right))
    }

    func testAnExternalSelectionOfAnotherPhotoReplacesTheActivePhotoAndNilClosesTheComparison() {
        XCTAssertEqual(
            ComparePairRules.afterExternalSelection(newID: 5, left: 3, right: 9, active: .right), .replace(active: .right, with: 5)
        )
        XCTAssertEqual(
            ComparePairRules.afterExternalSelection(newID: 5, left: 3, right: 9, active: .left), .replace(active: .left, with: 5)
        )
        XCTAssertEqual(ComparePairRules.afterExternalSelection(newID: nil, left: 3, right: 9, active: .right), .close)
    }

    func testThePaneHelperGivesTheOtherSide() {
        XCTAssertEqual(ViewerPane.left.other, .right)
        XCTAssertEqual(ViewerPane.right.other, .left)
    }

    // MARK: Invariant C1

    /// Générateur à graine fixe : mêmes jeux à chaque exécution.
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    private func expectedNeighbour(of active: Int64, other: Int64, in grid: [Int64], step: Int) -> Int64? {
        guard let index = grid.firstIndex(of: active) else { return nil }
        let direction = step > 0 ? 1 : -1
        var i = index + direction
        while grid.indices.contains(i) {
            if grid[i] != other { return grid[i] }
            i += direction
        }
        return nil
    }

    func testC1HoldsOnFixedAndRandomGrids() {
        var generator = SeededGenerator(state: 0xC0FFEE)
        for round in 0..<400 {
            let count = Int.random(in: 0...9, using: &generator)
            let grid = Array(Set((0..<count).map { _ in Int64.random(in: 1...40, using: &generator) })).shuffled(using: &generator)
            let active = Int64.random(in: 1...45, using: &generator)
            let other = Int64.random(in: 1...45, using: &generator)
            for step in [-1, 1] {
                let result = ComparePairRules.neighbour(of: active, other: other, in: grid, step: step)
                if let result {
                    XCTAssertNotEqual(result, active, "tour \(round) : jamais la photo active")
                    XCTAssertNotEqual(result, other, "tour \(round) : jamais l'autre photo (C1)")
                    XCTAssertTrue(grid.contains(result), "tour \(round) : une photo de la grille affichée")
                }
                if active != other {
                    XCTAssertEqual(result, expectedNeighbour(of: active, other: other, in: grid, step: step), "tour \(round)")
                }
            }
            let selected = Int64.random(in: 1...45, using: &generator)
            if case let .open(left, right) = ComparePairRules.markAction(mark: active, selected: selected) {
                XCTAssertNotEqual(left, right, "tour \(round) : l'ouverture ne compare jamais une photo avec elle-même")
            }
        }
    }
}
