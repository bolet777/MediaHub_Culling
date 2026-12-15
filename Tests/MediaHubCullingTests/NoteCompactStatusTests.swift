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

  private func record(_ kind: FileWriteKind, failure: FileWriteFailure? = nil) -> FileWriteRecord {
    FileWriteRecord(
      assetID: 1, kind: kind, failureReason: failure, stars: 2, requestedClear: false,
      backupName: kind == .verified ? "b" : nil, writtenSHA256: kind == .verified ? "a" : nil,
      contentSHA256: kind == .verified ? "c" : nil, updatedAt: Date()
    )
  }

  private let differs = NoteDifferenceContent(culling: .stars(4), file: .stars(2))

  private func status(_ input: NoteCompactInput) -> NoteCompactStatusLine? {
    NoteCompactPresentation.make(input).status
  }

  // MARK: - Slice 071 : la ligne dit la note, pas l'écriture

  func testTheLineSaysTheNoteWhateverTheWriteState() {
    let cases: [(String, NoteCompactInput)] = [
      ("aucun enregistrement", base(detailCaption: "")),
      ("note retenue", base(record: record(.pending))),
      ("en file", base(queued: true)),
      ("en cours", base(writingNow: true, queued: true)),
      ("vérifiée", base(record: record(.verified))),
      ("vérifiée, relecture différente", base(record: record(.verified), readAgrees: false)),
      ("différence", base(difference: differs)),
      ("conflit", base(conflict: "Conflit", record: record(.verified))),
    ]
    for (name, input) in cases {
      let line = status(input)
      XCTAssertEqual(line?.id, .note, name)
      XCTAssertEqual(line?.shortLabel, DecisionRatingCopy.state(2), name)
      XCTAssertEqual(line?.needsAttention, false, name)
    }
  }

  func testTheLineDoesNotChangeFromQueuedToVerified() {
    let queued = status(base(queued: true, detailCaption: ""))
    let writing = status(base(writingNow: true, queued: true, detailCaption: ""))
    let verified = status(base(record: record(.verified), detailCaption: ""))
    XCTAssertEqual(queued, writing)
    XCTAssertEqual(writing, verified)
  }

  func testAFreshnessChangeIsSilent() {
    var changed = base(record: record(.verified))
    changed.writtenFileFreshness = .changed
    var unconfirmed = base(record: record(.verified))
    unconfirmed.writtenFileFreshness = .unconfirmed
    XCTAssertEqual(status(changed)?.id, .note)
    XCTAssertEqual(status(unconfirmed)?.id, .note)
  }

  func testAnUnratedPhotoSaysSo() {
    let input = base(displayed: .unrated(provenance: .none, differs: false, review: nil))
    XCTAssertEqual(status(input)?.shortLabel, DecisionRatingCopy.state(nil))
  }

  func testAFailureIsTheOnlyWriteMessage() {
    let input = base(record: record(.failed, failure: .locked), failed: .locked)
    XCTAssertEqual(status(input)?.id, .writeFailed)
    XCTAssertEqual(status(input)?.needsAttention, true)
  }

  func testAFailureStaysVisibleDuringARetry() {
    let input = base(record: record(.failed, failure: .locked), failed: .locked, writingNow: true)
    XCTAssertEqual(status(input)?.id, .writeFailed)
  }

  func testAnUnwritableFormatIsNotAFailure() {
    let refused = base(record: record(.failed, failure: .formatRefused), failed: .formatRefused, ecrivable: false)
    let line = status(refused)
    XCTAssertEqual(line?.id, .note)
    XCTAssertEqual(line?.iconName, "lock")
    XCTAssertEqual(line?.needsAttention, false)
    XCTAssertTrue(line?.detailText.contains("format") ?? false)
    XCTAssertEqual(line?.showsInfoButton, true)
  }

  func testANoteKeptInCullingShowsALockAndItsReason() {
    let disabled = status(base(notesEnabled: false))
    XCTAssertEqual(disabled?.iconName, "lock")
    XCTAssertEqual(disabled?.detailText, FileWriteCopy.notesLater)
    let grant = status(base(needsGrant: true))
    XCTAssertEqual(grant?.iconName, "lock")
    XCTAssertEqual(grant?.detailText, FileWriteCopy.needGrant)
    let written = status(base())
    XCTAssertEqual(written?.iconName, "star")
    XCTAssertEqual(written?.showsInfoButton, false)
  }

  func testTheFiveCasesToCheckShareOneLine() {
    for kind in [ReviewKind.rejected, .invalid, .contradictory, .unreadable, .unsupported] {
      let line = status(base(displayed: .review(kind), writingNow: true, detailCaption: ""))
      XCTAssertEqual(line?.id, .fileNoteToCheck, "\(kind)")
      XCTAssertEqual(line?.shortLabel, L10n.text("NoteCompactPresentation.noteFichierAVerifier"))
      XCTAssertEqual(line?.detailText, NoteFilterText.reviewTitle(kind), "la raison précise reste dans le détail")
      XCTAssertEqual(line?.needsAttention, true)
    }
  }

  func testNoResolutionIsEverOffered() {
    let input = base(difference: differs, conflict: "Conflit")
    XCTAssertEqual(NoteCompactPresentation.make(input).actions.map(\.id), [.clearNote])
  }
}
