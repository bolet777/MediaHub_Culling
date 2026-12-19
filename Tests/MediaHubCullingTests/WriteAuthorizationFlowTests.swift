import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 091, US3 et US4 : « Autoriser… » n'active que le type de l'avis ; le menu de la bibliothèque
/// répare le signet et n'active que les types jamais accordés. Message préalable, puis sélecteur
/// sur le dossier parent ; aucune seconde fenêtre.
@MainActor
final class WriteAuthorizationFlowTests: XCTestCase {
    func testAUsableBookmarkAuthorizesOnlyTheNoticeTypeWithoutAnyWindow() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.2).write(to: jpeg)
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait { _ in box.relation(id, key: "reportage") == "local" }
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .keywords)

        box.model.authorizeFromNotice()
        await box.wait { _ in box.relation(id, key: "reportage") == "verified" }
        let stored = try XCTUnwrap(box.stored())
        XCTAssertEqual(stored.keywordsWriteEnabled, true)
        XCTAssertNil(stored.notesWriteEnabled, "seul le type de l'avis est activé")
        XCTAssertNil(stored.decisionsWriteEnabled)
        XCTAssertEqual(box.windows.total, 0)
        XCTAssertNil(box.model.writeAccess.notice)
        let packet = String(data: try Data(contentsOf: jpeg), encoding: .isoLatin1) ?? ""
        XCTAssertTrue(packet.contains("Reportage"))
    }

    func testAMissingBookmarkAsksOnceThenOpensThePickerAndWritesThePendingNote() async throws {
        let box = try AuthorizationBox(access: OpenFolderAccess())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        try KeywordFixtures.jpeg(shade: 0.3).write(to: jpeg)
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(3))
        await box.wait { $0.notes.ratings[id]?.value == 3 }
        await box.settle()
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)

        box.windows.folder = box.library.root
        box.model.authorizeFromNotice()
        await box.wait { RatingFileWrite.relectureApplication(jpeg) == .stars(3) && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(box.windows.alerts, 1, "un seul message, pas de seconde fenêtre d'activation")
        XCTAssertEqual(box.windows.folders, 1)
        XCTAssertEqual(box.windows.lastContext?.name, box.library.root.lastPathComponent)
        let stored = try XCTUnwrap(box.stored())
        XCTAssertNotNil(stored.writeBookmark)
        XCTAssertEqual(stored.notesWriteEnabled, true)
        XCTAssertNil(stored.decisionsWriteEnabled)
        XCTAssertNil(stored.keywordsWriteEnabled)
        XCTAssertNil(box.model.writeAccess.notice)
    }

    func testNotNowStopsBeforeThePicker() async throws {
        let box = try AuthorizationBox(access: OpenFolderAccess())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.35)
        try original.write(to: jpeg)
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(4))
        await box.wait { $0.notes.ratings[id]?.value == 4 }
        box.windows.confirm = false
        box.windows.folder = box.library.root
        box.model.authorizeFromNotice()
        await box.settle()
        XCTAssertEqual(box.windows.alerts, 1)
        XCTAssertEqual(box.windows.folders, 0)
        XCTAssertNil(box.stored()?.writeBookmark)
        XCTAssertNil(box.stored()?.notesWriteEnabled)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes, "l'avis reste")
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
    }

    func testCancellingThePickerChangesNothing() async throws {
        let box = try AuthorizationBox(access: OpenFolderAccess())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.4)
        try original.write(to: jpeg)
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(4))
        await box.wait { $0.notes.ratings[id]?.value == 4 }
        box.windows.folder = nil
        box.model.authorizeFromNotice()
        await box.settle()
        XCTAssertEqual(box.windows.alerts, 1)
        XCTAssertEqual(box.windows.folders, 1)
        XCTAssertNil(box.stored()?.writeBookmark)
        XCTAssertNil(box.stored()?.notesWriteEnabled)
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
    }

    func testAnotherFolderIsRefused() async throws {
        let box = try AuthorizationBox(access: OpenFolderAccess())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.45).write(to: box.url("a.jpg"))
        try await box.open()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(2))
        await box.wait { $0.notes.ratings[id]?.value == 2 }
        let other = try TemporaryLibrary(prefix: "culling-091-autre")
        defer { other.remove() }
        box.windows.folder = other.root
        box.model.authorizeFromNotice()
        await box.settle()
        XCTAssertNil(box.stored()?.writeBookmark)
        XCTAssertNil(box.stored()?.notesWriteEnabled)
        XCTAssertEqual(box.model.decisionState.decisionError, FileWriteCopy.grantMismatch(libraryName: box.library.root.lastPathComponent))
    }

    func testTheLibraryMenuActivatesOnlyNeverGrantedTypes() async throws {
        let box = try AuthorizationBox(access: OpenFolderAccess())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        try KeywordFixtures.jpeg(shade: 0.5).write(to: jpeg)
        try await box.open()
        let libraryID = try XCTUnwrap(box.stored()).id
        try box.model.catalog?.setDecisionsWriteEnabled(false, forLibrary: libraryID)
        await box.relaunch()
        XCTAssertTrue(box.model.writeAccess.menuOffersAuthorization(try XCTUnwrap(box.stored())))

        box.windows.folder = box.library.root
        box.model.authorizeFromLibraryMenu(libraryID: libraryID)
        await box.settle()
        XCTAssertEqual(box.windows.alerts, 1)
        XCTAssertEqual(box.windows.folders, 1)
        let stored = try XCTUnwrap(box.stored())
        XCTAssertNotNil(stored.writeBookmark)
        XCTAssertEqual(stored.notesWriteEnabled, true)
        XCTAssertEqual(stored.keywordsWriteEnabled, true)
        XCTAssertEqual(stored.decisionsWriteEnabled, false, "un type désactivé par son menu reste désactivé")
        XCTAssertFalse(box.model.writeAccess.menuOffersAuthorization(stored))
    }

    func testTheLibraryMenuRepairsACorruptBookmarkAndResumesTheKeptNote() async throws {
        let box = try AuthorizationBox(access: AuthorizationTwoBookmarks())
        defer { box.close() }
        let jpeg = box.url("a.jpg")
        try KeywordFixtures.jpeg(shade: 0.6).write(to: jpeg)
        try await box.open(enablesWrites: true)
        let libraryID = try XCTUnwrap(box.stored()).id
        try box.model.catalog?.updateWriteBookmark(Data("corrompu".utf8), forLibrary: libraryID)
        await box.relaunch()
        let id = try box.select("a.jpg")
        box.model.rate(PhotoRating(4))
        await box.wait { $0.notes.ratings[id]?.value == 4 }
        await box.settle()
        XCTAssertEqual(box.model.writeAccess.notice?.kind, .notes)
        XCTAssertTrue(box.model.writeAccess.menuOffersAuthorization(try XCTUnwrap(box.stored())))

        box.windows.folder = box.library.root
        box.model.authorizeFromLibraryMenu(libraryID: libraryID)
        await box.wait { RatingFileWrite.relectureApplication(jpeg) == .stars(4) && $0.noteWriting.fileWriteInFlight == false }
        XCTAssertEqual(box.windows.alerts, 1)
        XCTAssertEqual(box.windows.folders, 1)
        let stored = try XCTUnwrap(box.stored())
        XCTAssertEqual(stored.notesWriteEnabled, true)
        XCTAssertEqual(stored.decisionsWriteEnabled, true)
        XCTAssertEqual(stored.keywordsWriteEnabled, true)
        XCTAssertFalse(box.model.writeAccess.menuOffersAuthorization(stored))
        XCTAssertNil(box.model.writeAccess.notice)
    }

    /// T011 : visibilité et état de l'entrée du menu, sur des valeurs de bibliothèque.
    func testTheLibraryMenuEntryRules() {
        func library(_ notes: Bool?, _ decisions: Bool?, _ keywords: Bool?, state: LibraryState = .online) -> Bibliotheque {
            var value = Bibliotheque(
                id: 1, name: "Librairie", bookmark: Data("r".utf8), writeBookmark: Data("w".utf8),
                volumeUUID: nil, lastPath: "/Volumes/Photos/Photos/Librairie", state: state
            )
            value.notesWriteEnabled = notes
            value.decisionsWriteEnabled = decisions
            value.keywordsWriteEnabled = keywords
            return value
        }
        XCTAssertTrue(WriteAuthorizationRules.menuOffered(library(nil, true, true), bookmarkUsable: true))
        XCTAssertFalse(WriteAuthorizationRules.menuOffered(library(true, false, true), bookmarkUsable: true))
        XCTAssertTrue(WriteAuthorizationRules.menuOffered(library(true, false, false), bookmarkUsable: false))
        XCTAssertFalse(WriteAuthorizationRules.menuOffered(library(false, false, false), bookmarkUsable: false))
        XCTAssertEqual(WriteAuthorizationRules.menuKinds(library(nil, false, nil)), [.notes, .keywords])
        XCTAssertTrue(WriteAuthorizationRules.menuEnabled(library(nil, nil, nil)))
        XCTAssertFalse(WriteAuthorizationRules.menuEnabled(library(nil, nil, nil, state: .missing)))
        XCTAssertEqual(
            WriteAuthorizationRules.requested([.notes, .decisions], library: library(nil, false, nil)), [.notes]
        )
    }

    /// T010 : le sélecteur s'ouvre sur le parent, et seule la bibliothèque y est acceptée.
    func testThePickerStartsOnTheParentAndAcceptsOnlyTheLibrary() throws {
        let parent = try TemporaryLibrary(prefix: "culling-091-parent")
        defer { parent.remove() }
        let libraryURL = parent.root.appendingPathComponent("Librairie")
        try FileManager.default.createDirectory(at: libraryURL, withIntermediateDirectories: true)
        let libraryPath = PathNormalization.canonicalPath(of: libraryURL)
        let start = try XCTUnwrap(WriteAuthorizationPanel.startDirectory(libraryPath: libraryPath))
        XCTAssertEqual(PathNormalization.canonicalPath(of: start), PathNormalization.canonicalPath(of: parent.root))
        XCTAssertNil(WriteAuthorizationPanel.startDirectory(libraryPath: "/nulle/part/Librairie"))

        XCTAssertTrue(WriteAuthorizationPanel.enables(candidatePath: libraryPath, libraryPath: libraryPath))
        XCTAssertTrue(WriteAuthorizationPanel.enables(
            candidatePath: PathNormalization.canonicalPath(of: parent.root), libraryPath: libraryPath
        ), "un parent reste ouvert pour la navigation")
        XCTAssertTrue(WriteAuthorizationPanel.enables(candidatePath: "/", libraryPath: libraryPath))
        XCTAssertFalse(WriteAuthorizationPanel.enables(candidatePath: libraryPath + "-bis", libraryPath: libraryPath))
        XCTAssertFalse(WriteAuthorizationPanel.enables(candidatePath: libraryPath + "/2024", libraryPath: libraryPath))
        XCTAssertTrue(WriteAuthorizationPanel.accepts(candidatePath: libraryPath, libraryPath: libraryPath))
        XCTAssertFalse(WriteAuthorizationPanel.accepts(
            candidatePath: PathNormalization.canonicalPath(of: parent.root), libraryPath: libraryPath
        ), "valider sans sélection rend le parent : refusé, le panneau reste ouvert")
    }

    func testTheTextsAreTheValidatedOnes() {
        XCTAssertEqual(
            WriteAuthorizationText.noteNotice,
            L10n.text("WriteAuthorization.noteNotice")
        )
        XCTAssertFalse(WriteAuthorizationText.alertTitle(libraryName: "Librairie").isEmpty)
        XCTAssertTrue(WriteAuthorizationText.alertText(libraryName: "Librairie").contains("Librairie"))
        XCTAssertTrue(WriteAuthorizationText.panelMessage(libraryName: "Librairie").contains("Librairie"))
        XCTAssertEqual(WriteAuthorizationText.noticeButton, L10n.text("WriteAuthorization.noticeButton"))
        XCTAssertEqual(WriteAuthorizationText.libraryMenu, L10n.text("WriteAuthorization.libraryMenu"))
    }
}
