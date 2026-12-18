import CullingCore
import CullingMedia
import XCTest

final class GridUpdatePlanTests: XCTestCase {
    private func photo(_ id: Int64, state: PhotoState = .present) -> Photo {
        Photo(id: id, libraryId: 1, relativePath: "p/IMG_\(id).jpg", fileExtension: "jpg", byteSize: 10,
              modifiedAt: Date(timeIntervalSince1970: 0), state: state)
    }

    private func photos(_ ids: [Int64]) -> [Photo] { ids.map { photo($0) } }

    private func plan(_ old: [Int64], _ new: [Int64], max: Int = 100) -> GridUpdatePlan {
        GridUpdatePlan.make(old: photos(old), new: photos(new), maximumIndividual: max)
    }

    // MARK: Table

    func testIdenticalListsAreUnchanged() {
        XCTAssertEqual(plan([1, 2, 3], [1, 2, 3]), .unchanged)
        XCTAssertEqual(plan([], []), .unchanged)
    }

    func testInsertionsAndRemovals() {
        XCTAssertEqual(plan([1, 2, 3], [1, 2, 3, 4, 5]), .cells(removals: [], insertions: [3, 4], reloads: []))
        XCTAssertEqual(plan([1, 2, 3, 4], [1, 4]), .cells(removals: [1, 2], insertions: [], reloads: []))
        XCTAssertEqual(plan([1, 2, 3], [2, 3, 9]), .cells(removals: [0], insertions: [2], reloads: []))
        XCTAssertEqual(plan([], [7, 8]), .cells(removals: [], insertions: [0, 1], reloads: []))
        XCTAssertEqual(plan([7, 8], []), .cells(removals: [0, 1], insertions: [], reloads: []))
    }

    func testChangedOrderOfCommonPhotosReloadsEverything() {
        XCTAssertEqual(plan([1, 2, 3], [3, 2, 1]), .reload)
        XCTAssertEqual(plan([1, 2, 3], [2, 1, 3]), .reload, "une photo déplacée")
        XCTAssertEqual(plan([1, 2, 3], [1, 3, 2, 9]), .reload)
    }

    func testAChangedStateAtAConstantIDReloadsOnlyThatCell() {
        let old = photos([1, 2, 3])
        var new = old
        new[1] = photo(2, state: .unreadable)
        XCTAssertEqual(GridUpdatePlan.make(old: old, new: new, maximumIndividual: 10), .cells(removals: [], insertions: [], reloads: [1]))
    }

    func testStateChangeCombinedWithInsertionUsesNewIndices() {
        let old = photos([1, 2])
        let new = [photo(0), photo(1, state: .unavailable), photo(2)]
        XCTAssertEqual(GridUpdatePlan.make(old: old, new: new, maximumIndividual: 10), .cells(removals: [], insertions: [0], reloads: [1]))
    }

    func testTheBoundIsCountedOnRemovalsPlusInsertions() {
        XCTAssertEqual(plan([1, 2, 3], [1, 2, 3, 4, 5], max: 2), .cells(removals: [], insertions: [3, 4], reloads: []), "n")
        XCTAssertEqual(plan([1, 2, 3], [1, 2, 3, 4, 5], max: 1), .reload, "n - 1")
        XCTAssertEqual(plan([1, 2, 3], [2, 3, 4], max: 2), .cells(removals: [0], insertions: [2], reloads: []))
        XCTAssertEqual(plan([1, 2, 3], [2, 3, 4], max: 1), .reload)
        XCTAssertEqual(plan([1, 2, 3], [2, 3, 4], max: 0), .reload)
        XCTAssertEqual(plan([1, 2], [1, 2], max: 0), .unchanged)
    }

    func testADuplicateIdentifierNeverStopsAndReloads() {
        XCTAssertEqual(plan([1, 2, 2], [1, 2, 3]), .reload)
        XCTAssertEqual(plan([1, 2, 3], [1, 3, 3]), .reload)
        XCTAssertEqual(plan([], [4, 4]), .reload)
        // Slice 090 : mêmes identifiants dans le même ordre, avec un doublon : chemin court, même réponse.
        XCTAssertEqual(
            GridUpdatePlan.make(
                old: photos([1, 2, 2]), new: [photo(1), photo(2, state: .unreadable), photo(2)], maximumIndividual: 10
            ),
            .reload
        )
    }

    func testTheResultIsDeterministic() {
        let old = photos([5, 1, 9, 3]), new = photos([5, 9, 3, 7])
        let first = GridUpdatePlan.make(old: old, new: new, maximumIndividual: 10)
        for _ in 0 ..< 5 { XCTAssertEqual(GridUpdatePlan.make(old: old, new: new, maximumIndividual: 10), first) }
    }

    // MARK: Modèle de référence (sans `difference(from:)`)

    /// Applique le plan à `old` et renvoie la liste obtenue.
    private func apply(_ plan: GridUpdatePlan, old: [Photo], new: [Photo]) -> [Photo]? {
        switch plan {
        case .unchanged: return old
        case .reload: return new
        case let .cells(removals, insertions, reloads):
            let removed = Set(removals)
            var result = old.enumerated().filter { !removed.contains($0.offset) }.map(\.element)
            for index in insertions {
                guard index <= result.count else { return nil }
                result.insert(new[index], at: index)
            }
            for index in reloads {
                guard index < result.count else { return nil }
                result[index] = new[index]
            }
            return result
        }
    }

    func testRandomSequencesAgainstTheReferenceModel() {
        var generator = SeededGenerator(seed: 0x012_C0FFEE)
        for round in 0 ..< 500 {
            let universe = Int64(Int.random(in: 1 ... 40, using: &generator))
            var old = (1 ... universe).filter { _ in Bool.random(using: &generator) }.map { photo($0) }
            var new = old
            switch round % 5 {
            case 0: new = (1 ... universe).filter { _ in Bool.random(using: &generator) }.map { photo($0) }.sorted { $0.id < $1.id }
                old = old.sorted { $0.id < $1.id }
            case 1: new.shuffle(using: &generator)
            case 2: new = new.map { Bool.random(using: &generator) ? photo($0.id, state: .unreadable) : $0 }
            case 3:
                new.removeAll { _ in Int.random(in: 0 ..< 4, using: &generator) == 0 }
                new.append(contentsOf: ((universe + 1) ... (universe + 3)).filter { _ in Bool.random(using: &generator) }.map { photo($0) })
            default:
                if round % 10 == 4, let first = new.first { new.append(first) }
            }
            let bound = Int.random(in: 0 ... 30, using: &generator)
            let plan = GridUpdatePlan.make(old: old, new: new, maximumIndividual: bound)
            let context = "ronde \(round), plan \(plan)"

            if old == new { XCTAssertEqual(plan, .unchanged, context) } else { XCTAssertNotEqual(plan, .unchanged, context) }
            let hasDuplicate = Set(old.map(\.id)).count != old.count || Set(new.map(\.id)).count != new.count
            if hasDuplicate { XCTAssertEqual(plan, .reload, context); continue }
            guard case let .cells(removals, insertions, reloads) = plan else { continue }
            XCTAssertLessThanOrEqual(removals.count + insertions.count, bound, context)
            let common = Set(old.map(\.id)).intersection(new.map(\.id))
            XCTAssertEqual(old.map(\.id).filter(common.contains), new.map(\.id).filter(common.contains), "P3 " + context)
            for index in reloads {
                XCTAssertTrue(common.contains(new[index].id), "P5 " + context)
                XCTAssertNotEqual(old.first { $0.id == new[index].id }, new[index], "P5 " + context)
            }
            XCTAssertEqual(apply(plan, old: old, new: new), new, "P2 " + context)
            XCTAssertEqual(plan, GridUpdatePlan.make(old: old, new: new, maximumIndividual: bound), "P8 " + context)
        }
    }

    func testAFiftyThousandPhotoListIsPlannedWithoutQuadraticCost() {
        let old = photos(Array(1 ... 50_000))
        let reversed = photos(Array((1 ... 50_000).reversed()))
        let grown = photos(Array(1 ... 50_020))
        let start = Date()
        XCTAssertEqual(GridUpdatePlan.make(old: old, new: reversed, maximumIndividual: 2_000), .reload)
        XCTAssertEqual(GridUpdatePlan.make(old: old, new: grown, maximumIndividual: 2_000).isCells, true)
        XCTAssertEqual(GridUpdatePlan.make(old: old, new: [], maximumIndividual: 2_000), .reload)
        // Ce n'est pas une mesure de performance (aucun seuil de machine) : une borne très large contre un calcul quadratique.
        XCTAssertLessThan(Date().timeIntervalSince(start), 30)
    }
}

private extension GridUpdatePlan {
    var isCells: Bool { if case .cells = self { return true } else { return false } }
}

/// Générateur déterministe (SplitMix64) pour des séquences reproductibles.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
