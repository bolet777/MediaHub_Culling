import XCTest
@testable import CullingCore

final class CapturePairTargetRulesTests: XCTestCase {
    private func single(_ id: Int64) -> BrowseEntry {
        BrowseEntry(identity: id, kind: .single, memberIDs: [id])
    }

    private func couple(jpeg: Int64, dng: Int64) -> BrowseEntry {
        BrowseEntry(identity: jpeg, kind: .couple, memberIDs: [jpeg, dng])
    }

    private func selection(_ ids: [Int64], anchor: Int64? = nil) -> SelectionSnapshot {
        SelectionSnapshot(order: ids, anchor: anchor ?? ids.last)
    }

    func testRegroupSelectsTheJPEGEntryWhenEitherMemberWasSelected() {
        let before = [single(1), single(2)]
        let after = [couple(jpeg: 1, dng: 2)]
        let fromJPEG = SelectionTransition.remap(selection([1]), from: before, to: after)
        XCTAssertEqual(fromJPEG.order, [1])
        let fromDNG = SelectionTransition.remap(selection([2]), from: before, to: after)
        XCTAssertEqual(fromDNG.order, [1])
        let fromBoth = SelectionTransition.remap(selection([2, 1]), from: before, to: after)
        XCTAssertEqual(fromBoth.order, [1])
        XCTAssertEqual(BrowsePublication.expand(fromBoth.order, entries: after), [1, 2])
        let fromNeither = SelectionTransition.remap(selection([]), from: before, to: after)
        XCTAssertEqual(fromNeither, .empty)
    }

    func testSeparateSelectsBothAndKeepsTheJPEGPrimary() {
        let before = [couple(jpeg: 1, dng: 2)]
        let after = [single(2), single(1)]
        let selected = SelectionTransition.remap(selection([1]), from: before, to: after)
        XCTAssertEqual(selected.order, [2, 1])
        XCTAssertEqual(selected.primary, 1)
        let idle = SelectionTransition.remap(.empty, from: before, to: after)
        XCTAssertEqual(idle, .empty)
    }

    func testAFilterThatKeepsOneMemberDropsTheOtherFromTheSelection() {
        let before = [couple(jpeg: 1, dng: 2), single(3)]
        let jpegOnly = SelectionTransition.remap(selection([1, 3]), from: before, to: [single(1), single(3)])
        XCTAssertEqual(jpegOnly.order, [1, 3])
        XCTAssertEqual(BrowsePublication.expand(jpegOnly.order, entries: [single(1), single(3)]), [1, 3])
        let dngOnly = SelectionTransition.remap(selection([1]), from: before, to: [single(2)])
        XCTAssertEqual(dngOnly.order, [2])
        XCTAssertFalse(dngOnly.order.contains(1))
        let neither = SelectionTransition.remap(selection([1]), from: before, to: [single(3)])
        XCTAssertEqual(neither, .empty)
    }

    func testAFilterThatKeepsBothMembersStaysGrouped() {
        let entry = couple(jpeg: 1, dng: 2)
        let next = SelectionTransition.remap(selection([1]), from: [entry], to: [entry])
        XCTAssertEqual(next.order, [1])
        XCTAssertEqual(BrowsePublication.expand(next.order, entries: [entry]), [1, 2])
    }

    func testSelectAllExpandsCouplesWithoutDuplicatingFiles() {
        let entries = [
            couple(jpeg: 1, dng: 2), couple(jpeg: 3, dng: 4), couple(jpeg: 5, dng: 6),
            single(7), single(8), single(9), single(10),
        ]
        let all = entries.map(\.identity)
        let files = BrowsePublication.expand(all, entries: entries)
        XCTAssertEqual(files, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
        XCTAssertEqual(Set(files).count, 10)
    }

    func testConsultationDoesNotChangeTheEntryOrTheTarget() {
        let entry = couple(jpeg: 1, dng: 2)
        XCTAssertEqual(BrowseConsultation.fileID(entry: entry, choice: [:]), 1)
        XCTAssertEqual(BrowseConsultation.fileID(entry: entry, choice: [1: 2]), 2)
        XCTAssertEqual(entry.identity, 1)
        XCTAssertEqual(BrowsePublication.expand([entry.identity], entries: [entry]), [1, 2])
    }

    func testAnOrdinaryRefreshDropsWhatLeftAndAddsNothing() {
        let entries = [single(1), single(3)]
        let before = [single(1), single(2), single(3)]
        let next = SelectionTransition.remap(selection([1, 2, 3], anchor: 2), from: before, to: entries)
        XCTAssertEqual(next.order, [1, 3])
        XCTAssertEqual(next.anchor, 3)
        let kept = SelectionTransition.remap(selection([1, 3], anchor: 1), from: entries, to: entries)
        XCTAssertEqual(kept.order, [1, 3])
        XCTAssertEqual(kept.anchor, 1)
    }

    func testWriteReportNamesEachMemberAndNeverSaysTheCoupleWasWritten() {
        let written = CoupleWriteReport.text(jpeg: .written, dng: .localOnly)
        XCTAssertEqual(written, "JPEG écrit · DNG : dans Culling uniquement")
        XCTAssertFalse(written.contains("couple"))
        let refused = CoupleWriteReport.text(jpeg: .refused("refusé"), dng: .localOnly)
        XCTAssertFalse(refused.contains("JPEG écrit"))
        XCTAssertTrue(refused.contains("DNG : dans Culling uniquement"))
        let local = CoupleWriteReport.text(jpeg: .localOnly, dng: .localOnly)
        XCTAssertFalse(local.contains("écrit"))
        let outcome = CoupleWriteReport.outcome(jpegID: 1, jpeg: .written, dngID: 2, dng: .localOnly)
        XCTAssertEqual(outcome.members.map(\.photoID), [1, 2])
        XCTAssertEqual(outcome.members[1].state, .localOnly)
    }
}
