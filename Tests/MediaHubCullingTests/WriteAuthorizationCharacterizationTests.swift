import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 091, phase 1. Ce qui ne doit pas bouger quand l'autorisation d'écriture passe à l'ajout :
/// deux signets à l'ajout, choix conservés au rajout, écriture sans fenêtre quand tout est accordé,
/// mauvais dossier refusé, types indépendants, reprise des notes en attente.
/// Seul `WriteCharacterizationBox.makeModel` dépend des injections d'alertes que la slice retire.
@MainActor
final class WriteAuthorizationCharacterizationTests: XCTestCase {
    /// T001
    func testAddKeepsBothBookmarksAndLeavesTheThreeSettingsUnset() async throws {
        let box = try WriteCharacterizationBox(access: TwoBookmarksAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        let original = try KeywordFixtures.jpeg(shade: 0.21)
        try original.write(to: jpeg)
        try await box.open()
        let library = try XCTUnwrap(box.storedLibrary())
        XCTAssertFalse(library.bookmark.isEmpty)
        XCTAssertNotNil(library.writeBookmark)
        XCTAssertNotEqual(library.bookmark, library.writeBookmark)
        XCTAssertNil(library.notesWriteEnabled)
        XCTAssertNil(library.decisionsWriteEnabled)
        XCTAssertNil(library.keywordsWriteEnabled)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)
        XCTAssertEqual(box.windows.total, 0)
    }

    /// T002
    func testReAddingAKnownLibraryKeepsItsSettings() async throws {
        let box = try WriteCharacterizationBox(access: TwoBookmarksAccess())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.33).write(to: box.url("note.jpg"))
        try await box.open()
        box.model.performNotesWriteMenu()
        let before = try XCTUnwrap(box.storedLibrary())
        XCTAssertEqual(before.notesWriteEnabled, true)
        let writeBookmark = try XCTUnwrap(before.writeBookmark)

        await box.model.add(folder: box.library.root)
        await box.waitPhotos()
        let after = try XCTUnwrap(box.storedLibrary())
        XCTAssertEqual(after.id, before.id)
        XCTAssertEqual(after.notesWriteEnabled, true)
        XCTAssertNil(after.decisionsWriteEnabled)
        XCTAssertNil(after.keywordsWriteEnabled)
        XCTAssertEqual(after.writeBookmark, writeBookmark)
        XCTAssertEqual(box.windows.total, 0)
    }

    /// T003
    func testEnabledNotesWithAnOpeningBookmarkWriteWithoutAnyWindow() async throws {
        let box = try WriteCharacterizationBox(access: TwoBookmarksAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.44).write(to: jpeg)
        try await box.open()
        box.model.performNotesWriteMenu()
        XCTAssertEqual(box.storedLibrary()?.notesWriteEnabled, true)
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.rate(PhotoRating(4))
        await box.wait {
            RatingFileWrite.relectureApplication(jpeg) == .stars(4) && $0.noteWriting.fileWriteInFlight == false
        }
        XCTAssertEqual(box.windows.total, 0, "notes accordées et signet utilisable : aucune fenêtre")
    }

    /// T004
    func testGrantForAnotherFolderIsRefused() async throws {
        let box = try WriteCharacterizationBox(access: OpenFolderAccess())
        defer { box.close() }
        try KeywordFixtures.jpeg(shade: 0.5).write(to: box.url("note.jpg"))
        try await box.open()
        let library = try XCTUnwrap(box.storedLibrary())
        XCTAssertNil(library.writeBookmark, "ancienne bibliothèque : pas de signet d'écriture")
        let other = try TemporaryLibrary(prefix: "culling-091-autre")
        defer { other.remove() }
        let catalog = try XCTUnwrap(box.model.catalog)
        let access = LibraryAccess(catalog: catalog, folders: OpenFolderAccess())

        XCTAssertThrowsError(try access.grantWrite(for: library, folder: other.root)) { error in
            guard case CatalogError.writeGrantMismatch = error else {
                return XCTFail("attendu writeGrantMismatch, reçu \(error)")
            }
        }
        XCTAssertNil(try catalog.library(id: library.id)?.writeBookmark)

        let granted = try access.grantWrite(for: library, folder: box.library.root)
        XCTAssertNotNil(granted.writeBookmark)
        XCTAssertEqual(library.bookmark, granted.bookmark, "le signet de lecture n'est pas réécrit")
    }

    /// T005
    func testDisablingOneTypeLeavesTheOthers() async throws {
        let box = try WriteCharacterizationBox(access: TwoBookmarksAccess())
        defer { box.close() }
        let jpeg = box.url("note.jpg")
        try KeywordFixtures.jpeg(shade: 0.61).write(to: jpeg)
        try await box.open()
        let libraryID = try XCTUnwrap(box.storedLibrary()).id
        let id = try XCTUnwrap(box.model.photos.first).id
        box.model.applySelection(SelectionState(order: [id], anchor: id))
        box.model.performNotesWriteMenu()
        box.model.performDecisionsWriteMenu()
        try box.model.catalog?.setKeywordsWriteEnabled(true, forLibrary: libraryID)
        box.model.decide(.keep)
        await box.wait { Self.containsPick(jpeg, label: "3") && $0.noteWriting.fileWriteInFlight == false }
        box.model.rate(PhotoRating(3))
        await box.wait {
            RatingFileWrite.relectureApplication(jpeg) == .stars(3)
                && Self.containsPick(jpeg, label: "3") && $0.noteWriting.fileWriteInFlight == false
        }
        let written = try Data(contentsOf: jpeg)

        box.model.performDecisionsWriteMenu()
        let stored = try XCTUnwrap(box.storedLibrary())
        XCTAssertEqual(stored.decisionsWriteEnabled, false)
        XCTAssertEqual(stored.notesWriteEnabled, true)
        XCTAssertEqual(stored.keywordsWriteEnabled, true)
        XCTAssertEqual(try Data(contentsOf: jpeg), written, "désactiver n'efface rien dans le fichier")
        XCTAssertEqual(box.windows.total, 0)
    }

    /// T006
    func testPendingNotesResumeOnActivation() async throws {
        let box = try WriteCharacterizationBox(access: TwoBookmarksAccess())
        defer { box.close() }
        let first = box.url("a.jpg")
        let second = box.url("b.jpg")
        let firstOriginal = try KeywordFixtures.jpeg(shade: 0.12)
        let secondOriginal = try KeywordFixtures.jpeg(shade: 0.82)
        try firstOriginal.write(to: first)
        try secondOriginal.write(to: second)
        try await box.open()
        box.model.performNotesWriteMenu()
        box.model.performNotesWriteMenu()
        XCTAssertEqual(box.storedLibrary()?.notesWriteEnabled, false, "désactivées par le menu")

        let byName = Dictionary(uniqueKeysWithValues: box.model.photos.map {
            (URL(fileURLWithPath: $0.relativePath).lastPathComponent, $0.id)
        })
        let a = try XCTUnwrap(byName["a.jpg"])
        let b = try XCTUnwrap(byName["b.jpg"])
        box.model.applySelection(SelectionState(order: [a], anchor: a))
        box.model.rate(PhotoRating(2))
        await box.wait { $0.notes.ratings[a]?.value == 2 && $0.noteWriting.fileWriteInFlight == false }
        box.model.applySelection(SelectionState(order: [b], anchor: b))
        box.model.rate(PhotoRating(5))
        await box.wait { $0.notes.ratings[b]?.value == 5 && $0.noteWriting.fileWriteInFlight == false }
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(try Data(contentsOf: first), firstOriginal)
        XCTAssertEqual(try Data(contentsOf: second), secondOriginal)

        box.model.performNotesWriteMenu()
        await box.wait {
            RatingFileWrite.relectureApplication(first) == .stars(2)
                && RatingFileWrite.relectureApplication(second) == .stars(5)
                && $0.noteWriting.fileWriteInFlight == false
        }
        let firstWritten = try Data(contentsOf: first)
        let secondWritten = try Data(contentsOf: second)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(try Data(contentsOf: first), firstWritten, "chaque note est écrite une fois")
        XCTAssertEqual(try Data(contentsOf: second), secondWritten, "chaque note est écrite une fois")
        XCTAssertEqual(box.windows.total, 0)
    }

    private static func containsPick(_ url: URL, label: String) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        return data.range(of: Data("<digiKam:PickLabel>\(label)</digiKam:PickLabel>".utf8)) != nil
    }
}

/// Signet de lecture et signet d'écriture distincts dès l'ajout, comme `SystemFolderAccess`.
private struct TwoBookmarksAccess: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant {
        let path = PathNormalization.canonicalPath(of: url)
        return BookmarkGrant(
            bookmark: Data("lecture:".utf8) + Data(path.utf8), volumeUUID: nil,
            canonicalPath: path, name: url.lastPathComponent
        )
    }

    func makeInitialWriteGrant(for url: URL) throws -> BookmarkGrant {
        try OpenFolderAccess().makeWriteGrant(for: url)
    }

    func makeWriteGrant(for url: URL) throws -> BookmarkGrant {
        try makeInitialWriteGrant(for: url)
    }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }

    func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        OpenFolderAccess().openWrite(library)
    }
}

/// Compte toute fenêtre que le modèle ouvrirait : sélecteur d'écriture et alertes d'activation.
private final class WindowCount: @unchecked Sendable {
    var folders = 0
    var alerts = 0
    var total: Int { folders + alerts }
}

@MainActor
private final class WriteCharacterizationBox {
    let model: AppModel
    let library: TemporaryLibrary
    let backups: TemporaryLibrary
    let windows = WindowCount()
    private let support: URL
    private let preferencesName: String

    init(access: FolderAccessing) throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-091-\(UUID().uuidString)")
        preferencesName = "culling-091-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-091-lib")
        backups = try TemporaryLibrary(prefix: "culling-091-bak")
        model = Self.makeModel(
            access: access, support: support, preferencesName: preferencesName,
            backups: backups.root, windows: windows
        )
    }

    /// Seul endroit lié aux injections de la slice 091 : le message préalable refuse et compte,
    /// le sélecteur d'écriture annule et compte. Avant 091 : les trois alertes d'activation.
    private static func makeModel(
        access: FolderAccessing, support: URL, preferencesName: String, backups: URL, windows: WindowCount
    ) -> AppModel {
        AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: access, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { windows.folders += 1; return nil },
            confirmWriteAuthorization: { _ in windows.alerts += 1; return false },
            fileWriteBackups: backups
        )
    }

    func url(_ name: String) -> URL { library.url(name) }

    /// Relu dans le catalogue, pas dans la liste publiée.
    func storedLibrary() -> Bibliotheque? {
        guard let catalog = model.catalog, let id = model.selectedLibrary?.id else { return nil }
        return try? catalog.library(id: id)
    }

    func open() async throws {
        await model.start()?.value
        await model.add(folder: library.root)
        await waitPhotos()
    }

    func waitPhotos() async {
        let deadline = Date().addingTimeInterval(8)
        while model.photos.isEmpty || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(model.photos.isEmpty)
    }

    func wait(_ condition: @MainActor (AppModel) -> Bool) async {
        let deadline = Date().addingTimeInterval(8)
        while !condition(model), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(model))
    }

    func close() {
        model.shutDown()
        library.remove()
        backups.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }
}
