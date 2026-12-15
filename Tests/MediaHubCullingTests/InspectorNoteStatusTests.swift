import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 071 : la ligne de note ne suit plus l'écriture. Aucune combinaison d'enregistrement, de relecture,
/// de conflit ou de fraîcheur ne produit autre chose que la note ou un échec.
final class InspectorNoteStatusTests: XCTestCase {
    private func input(
        record: FileWriteRecord? = nil, readAgrees: Bool = true, conflict: String? = nil,
        freshness: WrittenFileFreshness = .fresh, writingNow: Bool = false, queued: Bool = false
    ) -> NoteCompactInput {
        NoteCompactInput(
            hasSelection: true, displayed: .stars(2, provenance: .culling, differs: false, review: nil),
            difference: nil, conflictText: conflict, record: record,
            detailCaption: "détail", readAgrees: readAgrees, externalSource: .file,
            extensionEcrivable: true, needsGrant: false, showsActivation: false, notesWriteEnabled: true,
            writingNow: writingNow, queuedWrite: queued, failure: nil, canWrite: true, canRestore: false,
            showManualWrite: false, showRestore: false, showGrant: false, resolveWriteEnabled: false,
            releaseEnabled: false, differenceSource: .file, writtenFileFreshness: freshness
        )
    }

    private let verified = FileWriteRecord(
        assetID: 1, kind: .verified, failureReason: nil, stars: 2, requestedClear: false,
        backupName: "b", writtenSHA256: "a", contentSHA256: "c", updatedAt: Date()
    )

    /// Propriété : sur toutes les combinaisons, la ligne est la note neutre, sauf un échec enregistré.
    func testOnlyAFailureLeavesTheNeutralLine() {
        let kinds: [FileWriteKind] = [.local, .pending, .verified, .failed]
        for kind in kinds { for agrees in [true, false] { for conflict in [nil, "Conflit"] {
            for freshness in [WrittenFileFreshness.fresh, .changed, .unconfirmed] {
                for (writing, queued) in [(false, false), (false, true), (true, true)] {
                    var rec = verified
                    rec.kind = kind
                    if kind == .failed { rec.failureReason = .locked }
                    let status = NoteCompactPresentation.make(input(
                        record: rec, readAgrees: agrees, conflict: conflict, freshness: freshness,
                        writingNow: writing, queued: queued
                    )).status
                    let label = "\(kind) \(agrees) \(String(describing: conflict)) \(freshness) \(writing) \(queued)"
                    XCTAssertEqual(status?.id, kind == .failed ? .writeFailed : .note, label)
                    if kind != .failed {
                        XCTAssertEqual(status?.shortLabel, DecisionRatingCopy.state(2), label)
                        XCTAssertFalse(status?.needsAttention ?? true, label)
                    }
                }
            }
        } } }
    }

    func testAttentionListIsExactlyFailureAndFileNoteToCheck() {
        let attention: Set<NoteCompactStatusID> = [.writeFailed, .fileNoteToCheck]
        let calm: Set<NoteCompactStatusID> = [.noSelection, .note, .groupNote]
        for id in attention.union(calm) {
            let line = NoteCompactStatusLine(
                id: id, iconName: "x", shortLabel: "x", detailText: "x", showsInfoButton: false
            )
            XCTAssertEqual(line.needsAttention, attention.contains(id), "\(id)")
        }
    }
}
