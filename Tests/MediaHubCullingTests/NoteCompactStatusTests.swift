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
}