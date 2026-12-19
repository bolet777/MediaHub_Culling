import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 091, US2 : aucun geste n'ouvre de fenêtre. La valeur reste dans Culling, et un avis
/// apparaît seulement si l'écriture n'a jamais été accordée ou si le signet ne sert plus.
@MainActor
final class WriteAuthorizationNoticeTests: XCTestCase {
    func testAStarInANeverAuthorizedLibraryOpensNothingAndShowsTheNoteNotice() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.2)
        try original.write(to: jpeg)
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(3))
        await box.wait { $0.notes.ratings[id]?.value == 3 }
        await box.settle()
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)
        XCTAssertEqual(box.model.writeAccess.notice?.text, WriteAuthorizationText.noteNotice)
        XCTAssertEqual(box.model.noteCompactPresentation.status?.detailText, WriteAuthorizationText.noteNotice)
        XCTAssertNil(box.model.decisionState.decisionError)
    }

    func testADecisionInANeverAuthorizedLibraryOpensNothingAndShowsTheDecisionNotice() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.25)
        try original.write(to: jpeg)
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.decide(.maybe)
        await box.wait { $0.decisionState.decisions[id] == .maybe }
        await box.settle()
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .decisions)
        XCTAssertEqual(box.model.writeAccess.notice?.text, WriteAuthorizationText.decisionNotice)
    }

    func testAKeywordInANeverAuthorizedLibraryOpensNothingAndShowsTheKeywordNotice() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.3)
        try original.write(to: jpeg)
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait { _ in box.relation(id, key: "reportage") == "local" }
        await box.settle()
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .keywords)
        XCTAssertEqual(box.model.writeAccess.notice?.text, WriteAuthorizationText.keywordNotice)
        XCTAssertNil(box.stored()?.keywordsWriteEnabled)
    }

    func testAnOldLibraryWithNotesEnabledButNoBookmarkOpensNothing() async throws {
        let box = try AuthorizationBox(access: OpenFolderAccess())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.35)
        try original.write(to: jpeg)
        try await box.open()
        let libraryID = try XCTUnwrap(box.stored()).id
        try box.model.catalog?.setNotesWriteEnabled(true, forLibrary: libraryID)
        await box.relaunch()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(2))
        await box.wait { $0.notes.ratings[id]?.value == 2 }
        await box.settle()
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)

        box.model.retryPendingFileWrites()
        await box.settle()
        XCTAssertEqual(box.windows.total, 0, "« Réessayer » n'ouvre pas non plus de fenêtre")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
    }

    func testACorruptBookmarkWithNotesEnabledKeepsTheNoteAndShowsTheNotice() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.45)
        try original.write(to: jpeg)
        try await box.open(enablesWrites: true)
        let libraryID = try XCTUnwrap(box.stored()).id
        try box.model.catalog?.updateWriteBookmark(Data("corrompu".utf8), forLibrary: libraryID)
        await box.relaunch()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(5))
        await box.wait { $0.notes.ratings[id]?.value == 5 }
        await box.settle()
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)
        XCTAssertNil(box.model.decisionState.decisionError, "le signet perdu n'est pas présenté comme un échec")
        XCTAssertNotEqual(box.model.noteCompactPresentation.status?.id, .writeFailed)
    }

    /// T008b
    func testATypeDisabledByItsMenuShowsNoNotice() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.55)
        try original.write(to: jpeg)
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.performDecisionsWriteMenu()
        box.model.performDecisionsWriteMenu()
        XCTAssertEqual(box.stored()?.decisionsWriteEnabled, false)
        XCTAssertNil(box.stored()?.notesWriteEnabled)

        box.model.decide(.keep)
        await box.wait { $0.decisionState.decisions[id] == .keep }
        await box.settle()
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertNil(box.model.writeAccess.notice, "décisions désactivées par leur menu : aucun avis")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)

        box.model.rate(PhotoRating(3))
        await box.wait { $0.notes.ratings[id]?.value == 3 }
        await box.settle()
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes, "les notes jamais accordées gardent leur avis")

        box.model.performNotesWriteMenu()
        await box.wait { RatingFileWrite.relectureApplication(jpeg) == .stars(3) && $0.noteWriting.fileWriteInFlight == false }
        box.model.performNotesWriteMenu()
        XCTAssertEqual(box.stored()?.notesWriteEnabled, false)
        let written = try Data(contentsOf: jpeg)
        let libraryID = try XCTUnwrap(box.stored()).id
        try box.model.catalog?.updateWriteBookmark(Data("corrompu".utf8), forLibrary: libraryID)
        try box.model.catalog?.setKeywordsWriteEnabled(false, forLibrary: libraryID)
        await box.relaunch()
        let again = try box.select("a.jpg")
        box.model.rate(PhotoRating(1))
        box.model.decide(.reject)
        await box.wait { $0.notes.ratings[again]?.value == 1 && $0.decisionState.decisions[again] == .reject }
        await box.settle()
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertNil(box.model.writeAccess.notice, "signet invalide, types désactivés : aucun avis")
        XCTAssertEqual(box.model.noteCompactPresentation.status?.detailText, FileWriteCopy.notesLater)
        XCTAssertFalse(box.model.writeAccess.menuOffersAuthorization(try XCTUnwrap(box.stored())))
        XCTAssertEqual(try Data(contentsOf: jpeg), written)
    }

    func testTheNoticeRuleFollowsTheStoredChoice() {
        XCTAssertTrue(WriteAuthorizationRules.needsNotice(setting: nil, bookmarkUsable: true))
        XCTAssertTrue(WriteAuthorizationRules.needsNotice(setting: nil, bookmarkUsable: false))
        XCTAssertTrue(WriteAuthorizationRules.needsNotice(setting: true, bookmarkUsable: false))
        XCTAssertFalse(WriteAuthorizationRules.needsNotice(setting: true, bookmarkUsable: true))
        XCTAssertFalse(WriteAuthorizationRules.needsNotice(setting: false, bookmarkUsable: true))
        XCTAssertFalse(WriteAuthorizationRules.needsNotice(setting: false, bookmarkUsable: false))
    }
}
