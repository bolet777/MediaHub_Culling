import CullingCore
@testable import MediaHubCulling
import XCTest

/// Menu « … » de la note : entrées, ordre, conditions, absence sans entrée (FR-034), point d'attention (C-32, C-33,
/// C-36, C-37, C-41). Valeurs pures et rendu hors écran ; aucun menu n'est ouvert (un vrai menu système ne se pilote
/// pas hors écran : réserve consignée dans `verification.md`).
final class InspectorNoteMenuTests: XCTestCase {
    private func input(
        showsActivation: Bool = false, notesWriteEnabled: Bool = false, showManualWrite: Bool = false,
        showRestore: Bool = false, releaseEnabled: Bool = false, record: FileWriteRecord? = nil
    ) -> NoteCompactInput {
        NoteCompactInput(
            hasSelection: true, displayed: .stars(2, provenance: .culling, differs: false, review: nil),
            difference: nil, conflictText: nil, record: record, detailCaption: "", readAgrees: true,
            externalSource: .file, extensionEcrivable: true, needsGrant: false, showsActivation: showsActivation,
            notesWriteEnabled: notesWriteEnabled, writingNow: false, queuedWrite: false, failure: nil,
            canWrite: true, canRestore: true, showManualWrite: showManualWrite, showRestore: showRestore,
            showGrant: false, resolveWriteEnabled: false, releaseEnabled: releaseEnabled, differenceSource: .file
        )
    }

    func testGroupAndCoupleMenuHasNoFileWriteAction() {
        let plain = NoteCompactPresentation.groupActions(canRelease: false)
        XCTAssertEqual(plain.map(\.id), [.clearGroupNote])
        XCTAssertEqual(plain.first?.title, DecisionRatingCopy.clearLabel)
        let withRelease = NoteCompactPresentation.groupActions(canRelease: true)
        XCTAssertEqual(withRelease.map(\.id), [.clearGroupNote, .releaseFileNote])
        XCTAssertEqual(withRelease.last?.title, DecisionRatingCopy.releaseLabel)
        let forbidden: Set<NoteMenuActionID> = [.writeFile, .retryWrite, .cancelWrite, .grantFolder, .activateWrite, .deactivateWrite, .resolveWrite, .resolveTake]
        XCTAssertTrue(Set(withRelease.map(\.id)).isDisjoint(with: forbidden), "aucune action d'écriture de fichier pour un groupe")
        XCTAssertEqual(NoteCompactPresentation.groupStatus("Notes variées : 2 étoiles : 1 · sans note : 1").needsAttention, false)
    }

    func testSinglePhotoEntriesFollowTheirConditionsAndAnEmptyMenuIsHidden() {
        // Aucune entrée : le menu n'est pas affiché (FR-034).
        XCTAssertEqual(NoteCompactPresentation.make(input()).actions, [])
        XCTAssertEqual(NoteCompactPresentation.make(input(showsActivation: true)).actions.map(\.id), [.activateWrite])
        XCTAssertEqual(NoteCompactPresentation.make(input(notesWriteEnabled: true)).actions.map(\.id), [.deactivateWrite])
        XCTAssertEqual(
            NoteCompactPresentation.make(input(notesWriteEnabled: true, showManualWrite: true, showRestore: true, releaseEnabled: true)).actions.map(\.id),
            [.deactivateWrite, .writeFile, .cancelWrite, .releaseFileNote],
            "ordre : réglage d'écriture, écrire, restaurer, reprendre"
        )
    }

    func testOnlyStatusesThatAskForSomethingMarkTheMenu() {
        let calm: [NoteCompactStatusID] = [.unrated, .cullingOnlyFormat, .cullingOnlyActivation, .cullingOnlyGrant, .pendingWrite, .writingNow, .writtenVerified, .groupNote]
        let attention: [NoteCompactStatusID] = [.syncConflict, .notesDiffer, .writeFailed, .readDisagrees, .sidecarKeeps, .writtenFileChanged, .writtenFileUnconfirmed]
        for id in calm {
            XCTAssertFalse(NoteCompactStatusLine(id: id, iconName: "star", shortLabel: "x", detailText: "x", showsInfoButton: false).needsAttention, "\(id)")
        }
        for id in attention {
            XCTAssertTrue(NoteCompactStatusLine(id: id, iconName: "star", shortLabel: "x", detailText: "x", showsInfoButton: false).needsAttention, "\(id)")
        }
    }
}

/// Rendu : le menu existe pour une photo seule, porte « à traiter » dans un conflit, et le rendu n'écrit rien.
@MainActor
final class InspectorNoteMenuViewTests: XCTestCase {
    func testMenuMarkAndConflictStayVisibleAndRenderingWritesNothing() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        XCTAssertEqual(host.label("note-options-menu"), "Options de la note")
        XCTAssertTrue((host.value("note-options-menu") ?? "").isEmpty, "pas de marque d'attention pour une note calme")

        try await host.bench.makeNoteConflict(path: "conflit.jpg")
        try await host.settle()
        let folder = try host.snapshotOfFolder()
        let rows = try host.catalogRowCounts()
        XCTAssertEqual(host.label("note-compact-status"), "Notes en conflit", "le conflit reste visible")
        XCTAssertEqual(host.value("note-options-menu"), "à traiter", "le menu porte la marque d'attention")
        try await host.settle()
        XCTAssertEqual(try host.snapshotOfFolder(), folder, "afficher le conflit n'écrit aucun fichier")
        XCTAssertEqual(try host.catalogRowCounts(), rows, "afficher le conflit n'écrit rien dans le catalogue")
    }
}
