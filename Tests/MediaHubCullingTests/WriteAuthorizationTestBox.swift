import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 091. Compte chaque fenêtre que le modèle ouvrirait : message préalable et sélecteur d'écriture.
final class AuthorizationWindows: @unchecked Sendable {
    var alerts = 0
    var folders = 0
    var total: Int { alerts + folders }
    /// Réponse du message préalable : `true` pour « Continuer ».
    var confirm = true
    /// Dossier rendu par le sélecteur ; `nil` pour Annuler.
    var folder: URL?
    /// Contexte reçu par le sélecteur au moment où il s'ouvre.
    var lastContext: (name: String, directory: URL?)?
}

/// Signet de lecture et signet d'écriture distincts dès l'ajout, comme `SystemFolderAccess`.
struct AuthorizationTwoBookmarks: FolderAccessing {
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

@MainActor
final class AuthorizationBox {
    private(set) var model: AppModel
    let library: TemporaryLibrary
    let backups: TemporaryLibrary
    let windows = AuthorizationWindows()
    private let access: FolderAccessing
    private let support: URL
    private let preferencesName: String
    private var retired: [AppModel] = []

    init(access: FolderAccessing) throws {
        self.access = access
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-091-auth-\(UUID().uuidString)")
        preferencesName = "culling-091-auth-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-091-auth-lib")
        backups = try TemporaryLibrary(prefix: "culling-091-auth-bak")
        model = Self.makeModel(
            access: access, support: support, preferencesName: preferencesName,
            backups: backups.root, windows: windows, choice: nil
        )
    }

    static func makeModel(
        access: FolderAccessing, support: URL, preferencesName: String, backups: URL,
        windows: AuthorizationWindows, choice: FolderChoice?
    ) -> AppModel {
        AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: access, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { choice },
            chooseWriteFolder: {
                windows.folders += 1
                windows.lastContext = FolderPicker.grantContext
                return windows.folder
            },
            confirmWriteAuthorization: { _ in
                windows.alerts += 1
                return windows.confirm
            },
            fileWriteBackups: backups
        )
    }

    func url(_ name: String) -> URL { library.url(name) }

    /// Relu dans le catalogue, pas dans la liste publiée.
    func stored() -> Bibliotheque? {
        guard let catalog = model.catalog, let id = model.selectedLibrary?.id else { return nil }
        return try? catalog.library(id: id)
    }

    func open(enablesWrites: Bool = false) async throws {
        await model.start()?.value
        await model.add(folder: library.root, enablesWrites: enablesWrites)
        await waitPhotos()
    }

    /// Ferme et relance sur le même catalogue : la liste des bibliothèques est relue.
    func relaunch() async {
        model.shutDown()
        retired.append(model)
        model = Self.makeModel(
            access: access, support: support, preferencesName: preferencesName,
            backups: backups.root, windows: windows, choice: nil
        )
        await model.start()?.value
        await waitPhotos()
    }

    func select(_ name: String) throws -> Int64 {
        let id = try XCTUnwrap(model.photos.first {
            URL(fileURLWithPath: $0.relativePath).lastPathComponent == name
        }).id
        model.applySelection(SelectionState(order: [id], anchor: id))
        return id
    }

    func waitPhotos() async {
        let deadline = Date().addingTimeInterval(8)
        while model.photos.isEmpty || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(model.photos.isEmpty)
    }

    func wait(
        _ condition: @MainActor (AppModel) -> Bool, file: StaticString = #filePath, line: UInt = #line
    ) async {
        let deadline = Date().addingTimeInterval(8)
        while !condition(model), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(model), file: file, line: line)
    }

    /// Laisse passer une écriture qui ne devrait pas avoir lieu.
    func settle() async {
        await wait { $0.noteWriting.fileWriteInFlight == false }
        try? await Task.sleep(nanoseconds: 120_000_000)
    }

    func relation(_ id: Int64, key: String) -> String? {
        try? model.catalog?.keywordAssociations(forPhoto: id).first { $0.pathKey == key }?.relation
    }

    static func containsPick(_ url: URL, label: String) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        return data.range(of: Data("<digiKam:PickLabel>\(label)</digiKam:PickLabel>".utf8)) != nil
    }

    func close() {
        model.shutDown()
        library.remove()
        backups.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }
}
