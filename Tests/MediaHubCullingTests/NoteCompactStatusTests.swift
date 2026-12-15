import CullingCore
@testable import MediaHubCulling
import XCTest

final class NoteCompactStatusTests: XCTestCase {
  private func base(
    displayed: DisplayedNote = .stars(2, provenance: .culling, differs: false, review: nil),
    difference: NoteDifferenceContent? = nil, conflict: String? = nil,
    record: FileWriteRecord? = nil, readAgrees: Bool = true, failed: FileWriteFailure? = nil,
    writingNow: Bool = false, queued: Bool = false, ecrivable: Bool = true,
    notesEnabled: Bool = true, needsGrant: Bool = false, detailCaption: String = "détail"
  ) -> NoteCompactInput {
    NoteCompactInput(
      hasSelection: true, displayed: displayed, difference: difference, conflictText: conflict,
      record: record, detailCaption: detailCaption, readAgrees: readAgrees, externalSource: .file,
      extensionEcrivable: ecrivable, needsGrant: needsGrant, showsActivation: !notesEnabled,
      notesWriteEnabled: notesEnabled, writingNow: writingNow, queuedWrite: queued, failure: failed,
      canWrite: true, canRestore: false, showManualWrite: false, showRestore: false, showGrant: needsGrant,
      resolveWriteEnabled: false, releaseEnabled: false, differenceSource: .file
    )
  }

  func testConflictBeforeVerifiedSuccess() {
    let verified = FileWriteRecord(
      assetID: 1, kind: .verified, failureReason: nil, stars: 2, requestedClear: false,
      backupName: "b", writtenSHA256: "a", contentSHA256: "c", updatedAt: Date()
    )
    let withConflict = base(conflict: "Conflit", record: verified, readAgrees: true)
    XCTAssertEqual(NoteCompactPresentation.make(withConflict).status?.id, .syncConflict)

    let plain = base(record: verified, readAgrees: true)
    XCTAssertEqual(NoteCompactPresentation.make(plain).status?.id, .writtenVerified)
  }

  func testFormatRefusedDiffersFromWriteFailure() {
    let failed = base(
      record: FileWriteRecord(
        assetID: 1, kind: .failed, failureReason: .locked, stars: 2, requestedClear: false,
        backupName: nil, writtenSHA256: nil, contentSHA256: nil, updatedAt: Date()
      ),
      failed: .locked, ecrivable: true
    )
    XCTAssertEqual(NoteCompactPresentation.make(failed).status?.id, .writeFailed)

    let format = base(record: nil, ecrivable: false, detailCaption: "")
    XCTAssertEqual(NoteCompactPresentation.make(format).status?.id, .cullingOnlyFormat)
    XCTAssertTrue(NoteCompactPresentation.make(format).status?.detailText.contains("format") ?? false)
  }

  func testReviewStatesDistinctFromUnrated() {
    for kind in [ReviewKind.rejected, .invalid, .contradictory, .unreadable, .unsupported] {
      let input = base(displayed: .review(kind))
      let status = NoteCompactPresentation.make(input).status
      XCTAssertNotEqual(status?.id, .unrated)
      XCTAssertEqual(status?.shortLabel, NoteFilterText.reviewTitle(kind))
    }
  }

  func testWritingNowBeforePending() {
    let pending = base(
      record: FileWriteRecord(
        assetID: 1, kind: .pending, failureReason: nil, stars: 2, requestedClear: false,
        backupName: nil, writtenSHA256: nil, contentSHA256: nil, updatedAt: Date()
      ),
      writingNow: true, queued: true
    )
    XCTAssertEqual(NoteCompactPresentation.make(pending).status?.id, .writingNow)
  }

  func testNoDifferenceStatusWhenNotesAgree() {
    let input = base(difference: nil)
    XCTAssertNotEqual(NoteCompactPresentation.make(input).status?.id, .notesDiffer)
  }

  func testVerifiedWithoutReadAgreement() {
    let verified = FileWriteRecord(
      assetID: 1, kind: .verified, failureReason: nil, stars: 3, requestedClear: false,
      backupName: "b", writtenSHA256: "a", contentSHA256: "c", updatedAt: Date()
    )
    let input = base(record: verified, readAgrees: false)
    XCTAssertEqual(NoteCompactPresentation.make(input).status?.id, .readDisagrees)
  }

  // MARK: - Slice 070 : pendant l'écriture lancée par Culling, la ligne dit qu'on écrit

  private let differs = NoteDifferenceContent(culling: .stars(4), file: .stars(2))

  private var pendingRecord: FileWriteRecord {
    FileWriteRecord(
      assetID: 1, kind: .pending, failureReason: nil, stars: 4, requestedClear: false,
      backupName: nil, writtenSHA256: nil, contentSHA256: nil, updatedAt: Date()
    )
  }

  func testAWriteInFlightComesBeforeTheDifference() {
    let writing = base(difference: differs, writingNow: true, queued: true)
    XCTAssertEqual(NoteCompactPresentation.make(writing).status?.id, .writingNow)
    let queued = base(difference: differs, queued: true)
    XCTAssertEqual(NoteCompactPresentation.make(queued).status?.id, .pendingWrite)
    let remembered = base(difference: differs, record: pendingRecord)
    XCTAssertEqual(
      NoteCompactPresentation.make(remembered).status?.id, .notesDiffer,
      "une note retenue sans écriture en cours n'est pas une écriture active"
    )
    XCTAssertEqual(NoteCompactPresentation.make(base(record: pendingRecord)).status?.id, .pendingWrite)
  }

  func testAWriteInFlightComesBeforeTheConflict() {
    let input = base(conflict: "Conflit", writingNow: true, queued: true)
    XCTAssertEqual(NoteCompactPresentation.make(input).status?.id, .writingNow)
  }

  func testAStateToVerifyStaysFirstDuringAWrite() {
    let input = base(displayed: .review(.contradictory), difference: differs, writingNow: true)
    XCTAssertEqual(NoteCompactPresentation.make(input).status?.shortLabel, NoteFilterText.reviewTitle(.contradictory))
  }

  func testNoResolutionIsOfferedWhileWriting() {
    let input = base(difference: differs, writingNow: true, queued: true)
    let ids = NoteCompactPresentation.make(input).actions.map(\.id)
    XCTAssertFalse(ids.contains(.resolveWrite))
    XCTAssertFalse(ids.contains(.resolveTake))
  }

  func testWithoutAnActiveWriteTheDifferenceStillShows() {
    let input = base(difference: differs)
    XCTAssertEqual(NoteCompactPresentation.make(input).status?.id, .notesDiffer)
    let ids = NoteCompactPresentation.make(input).actions.map(\.id)
    XCTAssertTrue(ids.contains(.resolveWrite))
  }
}