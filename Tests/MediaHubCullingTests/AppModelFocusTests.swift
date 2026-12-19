import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Double de l'accès aux dossiers : le dossier choisi est lisible tel quel.
struct OpenFolderAccess: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant {
        let path = PathNormalization.canonicalPath(of: url)
        return BookmarkGrant(bookmark: Data(path.utf8), volumeUUID: nil, canonicalPath: path, name: url.lastPathComponent)
    }

    /// Nouveau signet d'écriture, construit depuis le chemin. Le signet de lecture n'est pas copié.
    func makeWriteGrant(for url: URL) throws -> BookmarkGrant {
        try makeGrant(for: url)
    }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }

    /// Le signet de lecture, souvent le chemin en UTF-8, n'ouvre pas l'écriture.
    /// Seul `writeBookmark` égal au chemin canonique le fait.
    func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        guard let data = library.writeBookmark, !data.isEmpty,
              let path = String(data: data, encoding: .utf8),
              PathNormalization.nfc(path) == PathNormalization.nfc(library.lastPath)
        else { return .unavailable(.inaccessible) }
        return .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }
}

/// Le modèle demande-t-il le focus de la grille aux quatre moments voulus ?
@MainActor
final class AppModelFocusTests: XCTestCase {
    private var folders: [TemporaryLibrary] = []
    private var support: URL!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-model-\(UUID().uuidString)")
        for index in 0..<2 {
            let library = try TemporaryLibrary(prefix: "culling-model-folder\(index)")
            for photo in 0..<4 { try library.addImage("p/IMG_\(photo).jpg", shade: Double(photo) / 5) }
            folders.append(library)
        }
    }

    override func tearDown() async throws {
        folders.forEach { $0.remove() }
        folders = []
        try? FileManager.default.removeItem(at: support)
    }

    /// Modèle démarré comme au lancement de l'application (catalogue vide).
    private func makeModel(chooser: @escaping @MainActor () -> URL?) async -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), chooseFolder: { chooser().map { FolderChoice(url: $0, enablesWrites: false) } }
        )
        await model.start()?.value
        return model
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 20_000_000) }
    }

    func testOpeningALibraryAsksForGridFocus() async {
        let model = await makeModel { nil }
        let before = model.gridFocusToken
        await model.add(folder: folders[0].root)
        XCTAssertGreaterThan(model.gridFocusToken, before)
        await waitUntil { model.photos.count == 4 }
        XCTAssertEqual(model.photos.count, 4)
        model.shutDown()
    }

    func testSwitchingLibraryAsksForFocusAndClearsSelection() async {
        let model = await makeModel { nil }
        await model.add(folder: folders[0].root)
        await model.add(folder: folders[1].root)
        await waitUntil { model.libraryList.libraries.count == 2 && model.photos.count == 4 }
        XCTAssertEqual(model.libraryList.libraries.count, 2)
        let firstID = model.libraryList.libraries.first { $0.id != model.selectedLibraryID }?.id ?? -1
        model.selectedPhotoID = model.photos.first?.id

        let before = model.gridFocusToken
        model.select(libraryID: firstID)
        XCTAssertGreaterThan(model.gridFocusToken, before)
        XCTAssertNil(model.selectedPhotoID, "la sélection ne passe pas d'une bibliothèque à l'autre")
        model.shutDown()
    }

    func testReturningFromTheAddPanelAsksForFocusWhetherValidatedOrCancelled() async {
        var answer: URL?
        let model = await makeModel { answer }

        let beforeCancel = model.gridFocusToken
        model.addFolder() // panneau annulé
        XCTAssertGreaterThan(model.gridFocusToken, beforeCancel)
        XCTAssertTrue(model.libraryList.libraries.isEmpty, "annuler n'ajoute rien")

        answer = folders[0].root
        let beforeValidate = model.gridFocusToken
        model.addFolder()
        XCTAssertGreaterThan(model.gridFocusToken, beforeValidate)
        await waitUntil { model.libraryList.libraries.count == 1 && model.photos.count == 4 }
        XCTAssertEqual(model.libraryList.libraries.count, 1)
        model.shutDown()
    }

    func testBecomingActiveAsksForFocus() async {
        let model = await makeModel { nil }
        let before = model.gridFocusToken
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        await waitUntil({ model.gridFocusToken != before }, timeout: 1)
        XCTAssertGreaterThan(model.gridFocusToken, before)
        model.shutDown()
    }
}
