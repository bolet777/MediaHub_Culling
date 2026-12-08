import CullingCore
@testable import MediaHubCulling
import XCTest

/// Statut court de la note : « Écrite dans le fichier » exige une écriture vérifiée, une relecture concordante,
/// aucun conflit ni différence **et** un fichier inchangé depuis l'écriture (FR-016).
final class InspectorNoteStatusTests: XCTestCase {
    private func input(
        record: FileWriteRecord? = nil, readAgrees: Bool = true, conflict: String? = nil,
        difference: NoteDifferenceContent? = nil, freshness: WrittenFileFreshness = .fresh
    ) -> NoteCompactInput {
        NoteCompactInput(
            hasSelection: true, displayed: .stars(2, provenance: .culling, differs: false, review: nil),
            difference: difference, conflictText: conflict, record: record,
            detailCaption: "détail", readAgrees: readAgrees, externalSource: .file,
            extensionEcrivable: true, needsGrant: false, showsActivation: false, notesWriteEnabled: true,
            writingNow: false, queuedWrite: false, failure: nil, canWrite: true, canRestore: false,
            showManualWrite: false, showRestore: false, showGrant: false, resolveWriteEnabled: false,
            releaseEnabled: false, differenceSource: .file, writtenFileFreshness: freshness
        )
    }

    private let verified = FileWriteRecord(
        assetID: 1, kind: .verified, failureReason: nil, stars: 2, requestedClear: false,
        backupName: "b", writtenSHA256: "a", contentSHA256: "c", updatedAt: Date()
    )

    func testFreshWriteIsStillReportedAsWritten() {
        let status = NoteCompactPresentation.make(input(record: verified, freshness: .fresh)).status
        XCTAssertEqual(status?.id, .writtenVerified)
        XCTAssertEqual(status?.shortLabel, "Écrite dans le fichier")
        XCTAssertEqual(status?.needsAttention, false)
    }

    func testChangedFileIsNeverReportedAsWritten() {
        let status = NoteCompactPresentation.make(input(record: verified, freshness: .changed)).status
        XCTAssertEqual(status?.id, .writtenFileChanged)
        XCTAssertEqual(status?.shortLabel, "Fichier modifié depuis l'écriture")
        XCTAssertEqual(status?.needsAttention, true)
    }

    func testUnconfirmedFileIsNeverReportedAsWritten() {
        let status = NoteCompactPresentation.make(input(record: verified, freshness: .unconfirmed)).status
        XCTAssertEqual(status?.id, .writtenFileUnconfirmed)
        XCTAssertEqual(status?.shortLabel, "État du fichier non confirmé")
        XCTAssertEqual(status?.needsAttention, true)
    }

    /// Propriété : sur toutes les combinaisons, « Écrite dans le fichier » n'apparaît jamais sans fraîcheur.
    func testWrittenIsNeverProducedWithoutFreshness() {
        let kinds: [FileWriteKind] = [.local, .pending, .verified, .failed]
        for kind in kinds { for agrees in [true, false] { for conflict in [nil, "Conflit"] {
            for freshness in [WrittenFileFreshness.fresh, .changed, .unconfirmed] {
                var rec = verified
                rec.kind = kind
                let status = NoteCompactPresentation.make(
                    input(record: rec, readAgrees: agrees, conflict: conflict, freshness: freshness)
                ).status
                if status?.id == .writtenVerified {
                    XCTAssertEqual(freshness, .fresh, "\(kind) \(agrees) \(String(describing: conflict))")
                    XCTAssertEqual(kind, .verified)
                    XCTAssertTrue(agrees)
                    XCTAssertNil(conflict)
                }
            }
        } } }
    }

    /// Conflit, différence, échec et relecture différente restent visibles et prennent le pas sur la fraîcheur.
    func testConflictsAndFailuresStayVisible() {
        XCTAssertEqual(
            NoteCompactPresentation.make(input(record: verified, conflict: "Conflit", freshness: .changed)).status?.id,
            .syncConflict
        )
        XCTAssertEqual(
            NoteCompactPresentation.make(input(record: verified, readAgrees: false, freshness: .changed)).status?.id,
            .readDisagrees
        )
        var failed = verified
        failed.kind = .failed
        failed.failureReason = .locked
        XCTAssertEqual(NoteCompactPresentation.make(input(record: failed)).status?.id, .writeFailed)
    }

    func testAttentionListIsExactlyTheContractList() {
        let attention: Set<NoteCompactStatusID> = [
            .syncConflict, .notesDiffer, .writeFailed, .readDisagrees, .sidecarKeeps,
            .reviewRejected, .reviewInvalid, .reviewContradictory, .reviewUnreadable, .reviewUnsupported,
            .writtenFileChanged, .writtenFileUnconfirmed,
        ]
        let calm: Set<NoteCompactStatusID> = [
            .noSelection, .unrated, .cullingOnlyFormat, .cullingOnlyActivation, .cullingOnlyGrant,
            .pendingWrite, .writingNow, .writtenVerified,
        ]
        for id in attention.union(calm) {
            let line = NoteCompactStatusLine(
                id: id, iconName: "x", shortLabel: "x", detailText: "x", showsInfoButton: false
            )
            XCTAssertEqual(line.needsAttention, attention.contains(id), "\(id)")
        }
    }
}
