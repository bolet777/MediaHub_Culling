import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 090 : l'index donne les résultats du calcul complet, après reconstruction comme après des mises à jour.
final class NoteDisplayIndexTests: XCTestCase {
    private let samples: [DisplayedNote] = [
        .unrated(provenance: .none, differs: false, review: nil),
        .stars(1, provenance: .culling, differs: false, review: nil),
        .stars(3, provenance: .file, differs: true, review: nil),
        .stars(5, provenance: .culling, differs: false, review: nil),
        .review(.unreadable),
        .unrated(provenance: .file, differs: false, review: .contradictory),
    ]

    func testARebuiltIndexMatchesTheFullComputation() {
        let notes = Dictionary(uniqueKeysWithValues: (0..<60).map { (Int64($0), samples[$0 % samples.count]) })
        var index = NoteDisplayIndex()
        index.rebuild(Array(notes.keys) + [3, 4], note: { notes[$0]! })
        assertMatches(index, notes)
    }

    func testUpdatesKeepTheIndexEqualToTheFullComputation() {
        var notes = Dictionary(uniqueKeysWithValues: (0..<40).map { (Int64($0), samples[0]) })
        var index = NoteDisplayIndex()
        index.rebuild(Array(notes.keys), note: { notes[$0]! })
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            let id = Int64.random(in: 0..<40, using: &generator)
            let note = samples.randomElement(using: &generator)!
            notes[id] = note
            index.update(id, to: note)
        }
        assertMatches(index, notes)
    }

    func testAPhotoOutsideTheLibraryIsIgnored() {
        var index = NoteDisplayIndex()
        index.rebuild([1], note: { _ in self.samples[0] })
        index.update(99, to: samples[3])
        XCTAssertNil(index.keys[99])
        XCTAssertEqual(index.counts.unrated, 1)
        XCTAssertEqual(index.counts.atLeast, [:])
    }

    private func assertMatches(
        _ index: NoteDisplayIndex, _ notes: [Int64: DisplayedNote], file: StaticString = #filePath, line: UInt = #line
    ) {
        let expected = NoteFilterCounts.tally(Array(notes.values))
        XCTAssertEqual(index.counts.unrated, expected.unrated, file: file, line: line)
        XCTAssertEqual(index.counts.atLeast, expected.atLeast, file: file, line: line)
        XCTAssertEqual(index.counts.review, expected.review, file: file, line: line)
        XCTAssertEqual(index.keys, notes.mapValues(NoteDisplayIndex.key(for:)), file: file, line: line)
    }
}
