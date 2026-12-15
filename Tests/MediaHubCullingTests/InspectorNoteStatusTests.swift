import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 071 : seuls un échec et une note de fichier à vérifier demandent l'attention.
final class InspectorNoteStatusTests: XCTestCase {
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
