import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Cible mixte, bilan d'écriture, filtre et collection intelligente après un refus de fichier.
/// Catalogue et fichiers temporaires, sans fenêtre réelle.
@MainActor
final class KeywordAssociationModelTests: XCTestCase {
    func testMixedTargetSummaryKeepsAssociationsAndFindsRefusedPhoto() async throws {
        let box = try MixedKeywordBox(access: BothMixedKeywordGrants())
        defer { box.close() }
        let okURL = box.url("ok.jpg")
        let refuseURL = box.url("refuse.gif")
        let aloneURL = box.url("seul.jpg")
        let okOriginal = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.22)
        let refuseOriginal = Data("a.gif".utf8)
        let aloneOriginal = try KeywordFixtures.jpeg(shade: 0.77)
        try okOriginal.write(to: okURL)
        try refuseOriginal.write(to: refuseURL)
        try aloneOriginal.write(to: aloneURL)
        try await box.open()
        let libraryID = try XCTUnwrap(box.model.selectedLibrary).id
        // Slice 091 : l'accord des mots-clés est posé avant le geste ; le geste n'ouvre plus de modale.
        try box.model.catalog?.setKeywordsWriteEnabled(true, forLibrary: libraryID)
        await box.wait { $0.selectedLibrary?.keywordsWriteEnabled == true }
        let okID = try photoID(box.model, path: "ok.jpg")
        let refuseID = try photoID(box.model, path: "refuse.gif")
        let aloneID = try photoID(box.model, path: "seul.jpg")
        box.model.applySelection(SelectionState(order: [okID, refuseID], anchor: refuseID))
        box.model.toggleKeywordPicker()
        box.model.addKnownKeyword(pathKey: "reportage", displayPath: "Reportage", components: ["Reportage"])
        await box.wait {
            self.relation($0, id: okID, key: "reportage") == "verified"
                && self.relation($0, id: refuseID, key: "reportage") == "failed"
        }
        XCTAssertEqual(box.model.keywordPicker.notice, "1 écrits, 0 en attente, 1 en échec.")
        XCTAssertNotEqual(try Data(contentsOf: okURL), okOriginal)
        XCTAssertEqual(try Data(contentsOf: refuseURL), refuseOriginal)
        XCTAssertEqual(try Data(contentsOf: aloneURL), aloneOriginal)
        XCTAssertFalse(FileManager.default.fileExists(atPath: refuseURL.deletingPathExtension().appendingPathExtension("xmp").path))
        XCTAssertNil(relation(box.model, id: aloneID, key: "reportage"))
        XCTAssertEqual(
            try box.model.catalog?.keywordAssociations(forPhoto: refuseID).map(\.pathKey),
            ["reportage"]
        )

        box.model.applyKeywordFilter(pathKey: "reportage", components: ["Reportage"])
        await box.wait {
            Set($0.displayedPhotos.map(\.id)) == [okID, refuseID]
        }

        let smart = try XCTUnwrap(
            box.model.catalog?.createSmartCollection(
                libraryID: libraryID, name: "Reportage local", components: ["Reportage"]
            )
        )
        await box.waitUntilCollections(count: 1)
        box.model.clearKeywordFilter()
        box.model.selectCollection(id: smart.id)
        await box.wait { Set($0.displayedPhotos.map(\.id)) == [okID, refuseID] }

        let catalog = box.support.appendingPathComponent("catalog")
        let cache = box.support.appendingPathComponent("cache")
        let preferences = box.preferencesName
        box.model.shutDown()
        let again = AppModel(
            catalogDirectory: catalog, cacheDirectory: cache,
            folders: BothMixedKeywordGrants(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: box.backups.root
        )
        defer { again.shutDown() }
        await again.start()?.value
        await box.waitPhotos(again)
        XCTAssertEqual(again.selectedLibrary?.keywordsWriteEnabled, true)
        let okAgain = try photoID(again, path: "ok.jpg")
        let refuseAgain = try photoID(again, path: "refuse.gif")
        XCTAssertEqual(relation(again, id: okAgain, key: "reportage"), "verified")
        XCTAssertEqual(relation(again, id: refuseAgain, key: "reportage"), "failed")
        XCTAssertEqual(try Data(contentsOf: refuseURL), refuseOriginal)
    }

    private func photoID(_ model: AppModel, path: String) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }).id
    }

    private func relation(_ model: AppModel, id: Int64, key: String) -> String? {
        try? model.catalog?.keywordAssociations(forPhoto: id).first { $0.pathKey == key }?.relation
    }
}

private struct BothMixedKeywordGrants: FolderAccessing {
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

    func makeWriteGrant(for url: URL) throws -> BookmarkGrant { try makeInitialWriteGrant(for: url) }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        .granted(FolderSession(url: URL(fileURLWithPath: library.lastPath), needsStop: false), refreshedBookmark: nil)
    }

    func openWrite(_ library: Bibliotheque) -> FolderAccessOutcome {
        OpenFolderAccess().openWrite(library)
    }
}

@MainActor
private final class MixedKeywordBox {
    let model: AppModel
    let library: TemporaryLibrary
    let backups: TemporaryLibrary
    let support: URL
    let preferencesName: String

    init(access: FolderAccessing) throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-keyword-model-\(UUID().uuidString)")
        preferencesName = "culling-keyword-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-keyword-model-lib")
        backups = try TemporaryLibrary(prefix: "culling-keyword-model-bak")
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: access, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true },
            fileWriteBackups: backups.root
        )
    }

    func url(_ name: String) -> URL { library.url(name) }

    func open() async throws {
        await model.start()?.value
        await model.add(folder: library.root)
        await waitPhotos(model)
    }

    func waitPhotos(_ model: AppModel) async {
        let deadline = Date().addingTimeInterval(8)
        while model.photos.count < 3 || model.libraryRun.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(model.photos.count, 3)
    }

    func waitUntilCollections(count: Int) async {
        let deadline = Date().addingTimeInterval(8)
        while model.collectionLists.collections.count < count, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(model.collectionLists.collections.count, count)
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