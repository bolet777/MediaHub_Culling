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

    func testGroupAndCoupleMenuOffersOnlyClear() {
        let actions = NoteCompactPresentation.groupActions()
        XCTAssertEqual(actions.map(\.id), [.clearNote])
        XCTAssertEqual(actions.first?.title, DecisionRatingCopy.clearLabel)
        XCTAssertEqual(NoteCompactPresentation.groupStatus("Notes variées : 2 étoiles : 1 · sans note : 1").needsAttention, false)
    }

    /// Slice 071 : « Sans note » si une note est posée, « Réessayer » après un échec. Rien d'autre.
    func testSinglePhotoMenuOffersClearAndRetryOnly() {
        XCTAssertEqual(NoteCompactPresentation.make(input()).actions.map(\.id), [.clearNote])
        XCTAssertEqual(
            NoteCompactPresentation.make(input(showsActivation: true, showManualWrite: true, showRestore: true, releaseEnabled: true)).actions.map(\.id),
            [.clearNote], "ni activation, ni écrire, ni restaurer, ni reprendre"
        )
        let failed = FileWriteRecord(
            assetID: 1, kind: .failed, failureReason: .locked, stars: 2, requestedClear: false,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil, updatedAt: Date()
        )
        XCTAssertEqual(
            NoteCompactPresentation.make(input(notesWriteEnabled: true, showManualWrite: true, record: failed)).actions.map(\.id),
            [.clearNote, .retryWrite]
        )
    }

    func testAnUnratedPhotoKeepsTheMenuWithClearDisabled() {
        var plain = input()
        plain.displayed = .unrated(provenance: .none, differs: false, review: nil)
        let actions = NoteCompactPresentation.make(plain).actions
        XCTAssertEqual(actions.map(\.id), [.clearNote], "le menu ne disparaît pas au clic")
        XCTAssertEqual(actions.first?.enabled, false)
        var none = input()
        none.hasSelection = false
        XCTAssertEqual(NoteCompactPresentation.make(none).actions, [], "sans sélection : aucun menu (FR-034)")
    }

    func testOnlyAFailureOrAFileNoteToCheckMarksTheMenu() {
        let calm: [NoteCompactStatusID] = [.noSelection, .note, .groupNote]
        let attention: [NoteCompactStatusID] = [.writeFailed, .fileNoteToCheck]
        for id in calm {
            XCTAssertFalse(NoteCompactStatusLine(id: id, iconName: "star", shortLabel: "x", detailText: "x", showsInfoButton: false).needsAttention, "\(id)")
        }
        for id in attention {
            XCTAssertTrue(NoteCompactStatusLine(id: id, iconName: "star", shortLabel: "x", detailText: "x", showsInfoButton: false).needsAttention, "\(id)")
        }
    }
}

/// Rendu : le menu existe pour une photo seule ; un conflit n'est plus montré (slice 071) ; le rendu n'écrit rien.
@MainActor
final class InspectorNoteMenuViewTests: XCTestCase {
    func testAConflictIsNotShownAndRenderingWritesNothing() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        XCTAssertEqual(host.label("note-options-menu"), "Options de la note")
        XCTAssertTrue((host.value("note-options-menu") ?? "").isEmpty, "pas de marque d'attention pour une note calme")

        try await host.bench.makeNoteConflict(path: "conflit.jpg")
        try await host.settle()
        let folder = try host.snapshotOfFolder()
        let rows = try host.catalogRowCounts()
        XCTAssertNotEqual(host.label("note-compact-status"), "Notes en conflit", "slice 071 : pas de choix à chaque clic")
        XCTAssertTrue((host.value("note-options-menu") ?? "").isEmpty, "aucune marque d'attention pour un conflit")
        try await host.settle()
        XCTAssertEqual(try host.snapshotOfFolder(), folder, "afficher le conflit n'écrit aucun fichier")
        XCTAssertEqual(try host.catalogRowCounts(), rows, "afficher le conflit n'écrit rien dans le catalogue")
    }
}
