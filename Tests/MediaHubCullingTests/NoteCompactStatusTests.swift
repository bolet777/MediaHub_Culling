import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 071, réduite en 072 : l'entrée ne porte plus ni écriture en cours, ni différence, ni conflit.
/// La ligne dit la note ; seuls un échec et une note de fichier à vérifier demandent l'attention.
final class NoteCompactStatusTests: XCTestCase {
  private func base(
    displayed: DisplayedNote = .stars(2, provenance: .culling, differs: false, review: nil),
    record: FileWriteRecord? = nil, failed: FileWriteFailure? = nil, ecrivable: Bool = true,
    notesEnabled: Bool = true, needsGrant: Bool = false, detailCaption: String = "détail",
    showManualWrite: Bool = false
  ) -> NoteCompactInput {
    NoteCompactInput(
      hasSelection: true, displayed: displayed, record: record, detailCaption: detailCaption,
      extensionEcrivable: ecrivable, needsGrant: needsGrant, notesWriteEnabled: notesEnabled,
      failure: failed, canWrite: true, showManualWrite: showManualWrite
    )
  }

  private func record(_ kind: FileWriteKind, failure: FileWriteFailure? = nil) -> FileWriteRecord {
    FileWriteRecord(
      assetID: 1, kind: kind, failureReason: failure, stars: 2, requestedClear: false,
      backupName: kind == .verified ? "b" : nil, writtenSHA256: kind == .verified ? "a" : nil,
      contentSHA256: kind == .verified ? "c" : nil, updatedAt: Date()
    )
  }

  private func status(_ input: NoteCompactInput) -> NoteCompactStatusLine? {
    NoteCompactPresentation.make(input).status
  }

  func testTheLineSaysTheNoteWhateverTheRecord() {
    for (name, rec) in [("aucun", nil), ("local", record(.local)), ("retenue", record(.pending)), ("vérifiée", record(.verified))] as [(String, FileWriteRecord?)] {
      let line = status(base(record: rec, detailCaption: ""))
      XCTAssertEqual(line?.id, .note, name)
      XCTAssertEqual(line?.shortLabel, DecisionRatingCopy.state(2), name)
      XCTAssertEqual(line?.needsAttention, false, name)
    }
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
    XCTAssertEqual(grant?.detailText, WriteAuthorizationText.noteNotice)
    let written = status(base())
    XCTAssertEqual(written?.iconName, "star")
    XCTAssertEqual(written?.showsInfoButton, false)
  }

  func testTheFiveCasesToCheckShareOneLine() {
    for kind in [ReviewKind.rejected, .invalid, .contradictory, .unreadable, .unsupported] {
      let line = status(base(displayed: .review(kind), detailCaption: ""))
      XCTAssertEqual(line?.id, .fileNoteToCheck, "\(kind)")
      XCTAssertEqual(line?.shortLabel, L10n.text("NoteCompactPresentation.noteFichierAVerifier"))
      XCTAssertEqual(line?.detailText, NoteFilterText.reviewTitle(kind), "la raison précise reste dans le détail")
      XCTAssertEqual(line?.needsAttention, true)
    }
  }

  func testRetryFollowsAFailureThatCanBeRetried() {
    let failed = base(record: record(.failed, failure: .locked), failed: .locked, showManualWrite: true)
    XCTAssertEqual(NoteCompactPresentation.make(failed).actions.map(\.id), [.clearNote, .retryWrite])
    XCTAssertEqual(NoteCompactPresentation.make(base()).actions.map(\.id), [.clearNote])
  }
}
