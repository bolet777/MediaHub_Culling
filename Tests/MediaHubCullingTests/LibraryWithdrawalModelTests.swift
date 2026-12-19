import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Retrait depuis le modèle : confirmation, bibliothèque affichée, lecture tardive,
/// collection affichée. JPEG synthétiques et catalogue temporaire. Aucun fichier supprimé.
@MainActor
final class LibraryWithdrawalModelTests: XCTestCase {
    private var folders: [TemporaryLibrary] = []
    private var fingerprints: [[String: FileFingerprint]] = []
    private var support: URL!
    private var preferencesName = ""
    private var models: [AppModel] = []

    private var catalogFile: URL {
        support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
    }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-withdraw-model-\(UUID().uuidString)", isDirectory: true)
        preferencesName = "culling-withdraw-model-\(UUID().uuidString)"
    }

    override func tearDown() async throws {
        models.forEach { $0.shutDown() }
        models = []
        for (folder, fingerprint) in zip(folders, fingerprints) {
            XCTAssertEqual(try folder.snapshot(), fingerprint, "aucun fichier du dossier temporaire n'a bougé")
            folder.remove()
        }
        folders = []
        fingerprints = []
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func testCancelKeepsTheLibraryAndConfirmShowsTheOneBelowThenTheOneAbove() async throws {
        let model = try await makeModel(count: 3)
        await waitUntil { model.libraryList.libraries.count == 3 && model.libraryRun.activeRun == nil && model.libraryRun.discovery == .idle }
        let ordered = model.libraryList.libraries
        let middle = ordered[1]

        model.select(libraryID: middle.id)
        await waitUntil { model.selectedLibraryID == middle.id && model.libraryRun.activeRun == nil }
        let token = model.gridFocusToken
        model.requestLibraryWithdrawal(id: middle.id)
        XCTAssertEqual(model.pendingLibraryWithdrawal?.id, middle.id)
        XCTAssertEqual(LibraryText.withdrawalTitle(middle.name), "Retirer « \(middle.name) » de Culling ?")
        XCTAssertEqual(
            LibraryText.withdrawalMessage,
            "Les fichiers du disque ne seront ni supprimés ni déplacés. La bibliothèque disparaît de la liste. Ses décisions et ses collections restent dans le catalogue."
        )
        XCTAssertEqual(model.libraryList.libraries.map(\.id), ordered.map(\.id), "rien n'est retiré avant la confirmation")
        model.requestGridFocus()
        XCTAssertEqual(model.gridFocusToken, token)
        model.cancelLibraryWithdrawal()
        XCTAssertNil(model.pendingLibraryWithdrawal)
        XCTAssertEqual(model.libraryList.libraries.map(\.id), ordered.map(\.id))
        XCTAssertGreaterThan(model.gridFocusToken, token)

        model.requestLibraryWithdrawal(id: middle.id)
        model.confirmLibraryWithdrawal()
        XCTAssertNil(model.pendingLibraryWithdrawal)
        XCTAssertEqual(model.libraryList.libraries.map(\.id), [ordered[0].id, ordered[2].id])
        XCTAssertEqual(model.selectedLibraryID, ordered[2].id, "la bibliothèque d'en dessous s'affiche")
        await waitUntil {
            model.libraryRun.activeRun == nil && model.photos.contains { $0.libraryId == ordered[2].id }
        }

        model.requestLibraryWithdrawal(id: ordered[2].id)
        model.confirmLibraryWithdrawal()
        XCTAssertEqual(model.libraryList.libraries.map(\.id), [ordered[0].id])
        XCTAssertEqual(model.selectedLibraryID, ordered[0].id, "la dernière retirée laisse celle d'au-dessus")

        model.requestLibraryWithdrawal(id: ordered[0].id)
        model.confirmLibraryWithdrawal()
        XCTAssertEqual(model.libraryList.libraries, [])
        XCTAssertNil(model.selectedLibraryID)
        XCTAssertEqual(model.photos, [])
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertEqual(model.libraryRun.discovery, .idle)
        XCTAssertNil(model.libraryRun.activeRun)
        try? await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(model.libraryList.libraries, [])
        XCTAssertNil(model.selectedLibraryID)
        XCTAssertEqual(model.photos, [])
        XCTAssertNil(model.keywordError)
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT hidden FROM src_root ORDER BY id", at: catalogFile), [["1"], ["1"], ["1"]])
    }

    func testAddingTheSameFolderAgainRestoresItsDecisionAndCollection() async throws {
        let folder = try rememberFolder(prefix: "culling-withdraw-back", file: "photo.jpg")
        let model = makeModel(folders: OpenFolderAccess())
        await model.start()?.value
        await model.add(folder: folder.root)
        await waitUntil { model.photos.count == 1 && model.libraryRun.activeRun == nil }
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let photoID = try XCTUnwrap(model.photos.first).id
        model.selectedPhotoID = photoID
        model.decide(.keep)
        model.beginCreatingManualCollection(addingSelectedPhoto: true)
        model.setCollectionDraftName("Tirage")
        model.submitCollectionDraft()
        await waitUntil { model.decisionState.decisions[photoID] == .keep && model.collectionLists.manualCollections.contains { $0.collection.name == "Tirage" } }

        model.requestLibraryWithdrawal(id: libraryID)
        model.confirmLibraryWithdrawal()
        XCTAssertEqual(model.libraryList.libraries, [])
        XCTAssertNil(model.selectedLibraryID)

        await model.add(folder: folder.root)
        await waitUntil {
            model.selectedLibraryID == libraryID && model.decisionState.decisions[photoID] == .keep
                && model.collectionLists.manualCollections.contains { $0.collection.name == "Tirage" }
                && model.libraryRun.activeRun == nil
        }
        XCTAssertEqual(model.photos.map(\.id), [photoID])
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT hidden FROM src_root", at: catalogFile), [["0"]])
        XCTAssertEqual(try TestCatalog.rawDecisionRows(at: catalogFile).map(\.flag), ["keep"])
    }

    func testALateReadDoesNotLandOnTheLibraryThatRemains() async throws {
        let first = try rememberFolder(prefix: "culling-withdraw-late-a", file: "alpha.jpg")
        let second = try rememberFolder(prefix: "culling-withdraw-late-b", file: "beta.jpg")
        let gate = Gate()
        let runs = Runs()
        let model = makeModel(folders: OpenFolderAccess()) { _ in
            LateIndexer(runs: runs, gate: gate)
        }
        await model.start()?.value
        await model.add(folder: first.root)
        await waitUntil { model.photos.contains { $0.relativePath == "alpha.jpg" } && model.libraryRun.activeRun == nil }
        let firstID = try XCTUnwrap(model.selectedLibraryID)

        await model.add(folder: second.root)
        await waitUntil {
            if case .running(_, 1) = model.libraryRun.keywordIndexing { return true }
            return false
        }
        let secondID = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertNotEqual(secondID, firstID)

        model.requestLibraryWithdrawal(id: secondID)
        model.confirmLibraryWithdrawal()
        XCTAssertEqual(model.selectedLibraryID, firstID)
        XCTAssertFalse(model.libraryList.libraries.contains { $0.id == secondID })
        await waitUntil { model.photos.map(\.relativePath) == ["alpha.jpg"] && model.libraryRun.activeRun == nil }
        XCTAssertNil(model.keywordError)

        await gate.open()
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertNil(model.keywordError, "le résultat tardif de la bibliothèque retirée est ignoré")
        XCTAssertEqual(model.selectedLibraryID, firstID)
        XCTAssertEqual(model.photos.map(\.relativePath), ["alpha.jpg"])
        XCTAssertEqual(model.libraryRun.discovery, .idle)
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT hidden FROM src_root WHERE id = \(secondID)", at: catalogFile), [["1"]])
    }

    func testADifferentKnownVolumeDoesNotBringTheLibraryBack() async throws {
        let folder = try rememberFolder(prefix: "culling-withdraw-volume", file: "photo.jpg")
        let access = VolumeFolderAccess()
        access.volumeUUID = "DISQUE-A"
        let model = makeModel(folders: access)
        await model.start()?.value
        await model.add(folder: folder.root)
        await waitUntil { model.photos.count == 1 && model.libraryRun.activeRun == nil }
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let photoID = try XCTUnwrap(model.photos.first).id
        model.selectedPhotoID = photoID
        model.decide(.keep)
        await waitUntil { model.decisionState.decisions[photoID] == .keep }
        model.requestLibraryWithdrawal(id: libraryID)
        model.confirmLibraryWithdrawal()
        XCTAssertEqual(model.libraryList.libraries, [])

        access.volumeUUID = "DISQUE-B"
        await model.add(folder: folder.root)
        XCTAssertEqual(model.notice, LibraryText.volumeRefusal)
        XCTAssertEqual(model.libraryList.libraries, [])
        XCTAssertNil(model.selectedLibraryID)
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT hidden, volume_uuid FROM src_root", at: catalogFile), [["1", "DISQUE-A"]])
        XCTAssertEqual(try TestCatalog.rawDecisionRows(at: catalogFile).map(\.flag), ["keep"])
    }

    func testDeletingTheDisplayedCollectionRemovesOnlyTheGrouping() async throws {
        let model = try await makeModel(count: 1)
        await waitUntil { model.photos.count == 1 && model.libraryRun.activeRun == nil }
        let photoID = try XCTUnwrap(model.photos.first).id
        model.selectedPhotoID = photoID
        model.decide(.keep)
        model.beginCreatingManualCollection(addingSelectedPhoto: true)
        model.setCollectionDraftName("Tirage")
        model.submitCollectionDraft()
        await waitUntil { model.collectionLists.manualCollections.count == 1 && model.decisionState.decisions[photoID] == .keep }
        let manualID = try XCTUnwrap(model.collectionLists.manualCollections.first).id
        model.selectManualCollection(id: manualID)
        XCTAssertEqual(model.viewScope.activeCollectionID, manualID)
        XCTAssertEqual(CollectionText.deleteMenu, "Supprimer la collection…")

        model.requestCollectionDeletion(id: manualID)
        XCTAssertEqual(model.pendingCollectionDeletion?.id, manualID)
        model.confirmCollectionDeletion()
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertNil(model.viewScope.memberPhotoIDs)
        XCTAssertEqual(model.displayedPhotos.map(\.id), [photoID])
        XCTAssertEqual(model.decisionState.decisions[photoID], .keep)
        XCTAssertEqual(model.photos.map(\.id), [photoID])

        let smart = try model.catalog!.createSmartCollection(
            libraryID: try XCTUnwrap(model.selectedLibraryID), name: "Lieux", components: ["Lieux"]
        )
        await waitUntil { model.collectionLists.collections.contains { $0.id == smart.id } }
        model.selectCollection(id: smart.id)
        XCTAssertEqual(model.viewScope.activeCollectionID, smart.id)
        model.requestCollectionDeletion(id: smart.id)
        model.confirmCollectionDeletion()
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertNil(model.viewScope.keywordFilter)
        XCTAssertEqual(model.displayedPhotos.map(\.id), [photoID])
        XCTAssertEqual(model.decisionState.decisions[photoID], .keep)
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_collection", at: catalogFile), [["0"]])
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM src_asset", at: catalogFile), [["1"]])
        XCTAssertEqual(try TestCatalog.rawDecisionRows(at: catalogFile).map(\.flag), ["keep"])
    }

    // MARK: - Aides

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition(), "délai dépassé")
    }

    private func rememberFolder(prefix: String, file: String) throws -> TemporaryLibrary {
        let folder = try TemporaryLibrary(prefix: prefix)
        try folder.addImage(file)
        folders.append(folder)
        fingerprints.append(try folder.snapshot())
        return folder
    }

    private func makeModel(count: Int) async throws -> AppModel {
        for index in 0..<count {
            _ = try rememberFolder(prefix: "culling-withdraw-\(index)", file: "photo.jpg")
        }
        let model = makeModel(folders: OpenFolderAccess())
        await model.start()?.value
        for folder in folders {
            await model.add(folder: folder.root)
        }
        return model
    }

    private func makeModel(
        folders access: FolderAccessing,
        indexer: (@Sendable (Catalog) -> any KeywordIndexing)? = { _ in IdleKeywordIndexer() }
    ) -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: access,
            preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: indexer,
            chooseFolder: { nil }
        )
        models.append(model)
        return model
    }
}

private final class VolumeFolderAccess: FolderAccessing, @unchecked Sendable {
    var volumeUUID: String?

    func makeGrant(for url: URL) throws -> BookmarkGrant {
        let path = PathNormalization.canonicalPath(of: url)
        return BookmarkGrant(
            bookmark: Data(path.utf8), volumeUUID: volumeUUID, canonicalPath: path, name: url.lastPathComponent
        )
    }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }
}

private actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume() }
    }
}

private final class Runs: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func next() -> Int {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return count
    }
}

private struct LateIndexer: KeywordIndexing {
    let runs: Runs
    let gate: Gate

    func run(
        library: Bibliotheque, root: URL, retryUnreadable: Bool,
        progress: @Sendable (Int, Int) -> Void
    ) async -> KeywordIndexOutcome {
        let call = runs.next()
        guard call == 2 else { return .completed(read: 0, failedPhotos: 0) }
        progress(0, 1)
        await gate.wait()
        return .catalogFailed(read: 0, message: "tardif")
    }
}
