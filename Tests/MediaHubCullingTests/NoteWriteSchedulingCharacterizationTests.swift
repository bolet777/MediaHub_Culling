import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, W4 : comportements de la planification des écritures de note gardés pendant l'extraction de
/// son type. Aucune bibliothèque n'est accordée en écriture : rien n'est écrit dans un fichier.
@MainActor
final class NoteWriteSchedulingCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    func testWithoutAuthorizationANoteAndAGroupStayPendingAndNothingIsLaunched() async throws {
        let model = host.model!
        let a = try host.id("2024/03/a.jpg")
        let b = try host.id("2024/03/b.jpg")
        let c = try host.id("2024/03/c.jpg")
        try host.select(["2024/03/a.jpg"])
        model.rate(PhotoRating(4))
        await host.waitUntil { model.notes.fileWrites[a]?.kind == .pending }
        XCTAssertEqual(model.notes.fileWrites[a]?.kind, .pending, "la note reste en attente dans Culling")
        XCTAssertNil(model.notes.fileWrites[a]?.failureReason)
        XCTAssertEqual(model.notes.fileWrites[a]?.stars, 4)
        XCTAssertEqual(model.writeAccess.notice?.kind, .notes, "l'avis propose d'accorder l'écriture")
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 0)
        XCTAssertFalse(model.noteWriting.fileWriteInFlight)
        XCTAssertFalse(model.canWriteSelectedFile)
        XCTAssertTrue(model.selectedWriteWouldReplaceFile(), "la valeur n'est ni en file, ni vérifiée, ni déjà dans le fichier")

        try host.select(["2024/03/b.jpg", "2024/03/c.jpg"])
        model.rate(PhotoRating(2))
        await host.waitUntil { model.notes.fileWrites[b]?.kind == .pending && model.notes.fileWrites[c]?.kind == .pending }
        XCTAssertEqual(model.notes.fileWrites[b]?.stars, 2)
        XCTAssertEqual(model.notes.fileWrites[c]?.stars, 2)
        XCTAssertEqual(model.groupActions.groupResult?.retryFileWrite, false, "rien n'a échoué : pas de relance proposée")
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 0)

        model.retryPendingFileWrites()
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 0, "sans accord, la relance ne lance rien")
        model.rate(nil)
        await host.waitUntil { model.notes.ratings[b] == nil && model.notes.ratings[c] == nil }
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 0)
    }

    func testAFileGoneFromDiskIsAnnouncedAndRecordedAsMissing() async throws {
        let model = host.model!
        let path = "2024/03/a.jpg"
        let a = try host.id(path)
        try host.select([path])
        XCTAssertTrue(host.library.url(path).path.hasPrefix(host.library.root.path), "fichier de la bibliothèque de test")
        try FileManager.default.removeItem(at: host.library.url(path))
        model.rate(PhotoRating(3))
        XCTAssertEqual(
            model.decisionState.decisionError, FileWriteCopy.blocked(fileName: "a.jpg", reason: .missing, detail: nil),
            "l'absence du fichier est dite tout de suite"
        )
        await host.waitUntil { model.notes.fileWrites[a]?.kind == .failed }
        XCTAssertEqual(model.notes.fileWrites[a]?.failureReason, .missing)
        XCTAssertEqual(model.notes.fileWrites[a]?.stars, 3)
        XCTAssertEqual(model.notes.ratings[a]?.value, 3, "la note reste dans Culling")
        XCTAssertEqual(model.noteWriting.fileWriteLaunches, 0)
    }
}
