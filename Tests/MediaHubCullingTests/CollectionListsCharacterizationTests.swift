import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier C3 : caractérisation des listes de collections (intelligentes, manuelles) et des collections de la
/// photo sélectionnée avant leur extraction d'`AppModel`. Les listes suivent le catalogue, les appartenances
/// ne sont jamais celles d'une photo précédente, une collection affichée supprimée ailleurs rend la
/// bibliothèque, et les vues qui observent `AppModel` sont prévenues. Dossiers, catalogue et préférences
/// temporaires.
@MainActor
final class CollectionListsCharacterizationTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-collection-lists-\(UUID().uuidString)")
        preferencesName = "culling-test-collection-lists-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-collection-lists")
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Arbre"]), shade: 0.2), to: "a.jpg", in: library)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Banc"]), shade: 0.5), to: "b.jpg", in: library)
    }

    override func tearDown() async throws {
        models.forEach { $0.shutDown() }
        models = []
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func readyModel() async -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
        models.append(model)
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == 2 && model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
        return model
    }

    private func photo(_ name: String, in model: AppModel) throws -> Photo {
        try XCTUnwrap(model.photos.first { $0.relativePath == name })
    }

    func testBothListsFollowTheCatalogOfTheDisplayedLibrary() async throws {
        let model = await readyModel()
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), [])
        XCTAssertEqual(model.collectionLists.manualCollections.map(\.collection.name), [])

        _ = try catalog.createSmartCollection(libraryID: libraryID, name: "Arbres", components: ["Arbre"])
        await waitUntil { model.collectionLists.collections.map(\.collection.name) == ["Arbres"] }
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Arbres"])

        let a = try photo("a.jpg", in: model)
        _ = try catalog.createManualCollection(libraryID: libraryID, name: "Choix", addingPhotoID: a.id)
        await waitUntil { model.collectionLists.manualCollections.map(\.collection.name) == ["Choix"] }
        XCTAssertEqual(model.collectionLists.manualCollections.map(\.collection.name), ["Choix"])
        XCTAssertEqual(model.collectionLists.manualCollections.first?.presentCount, 1)
    }

    func testTheSelectedPhotosCollectionsAreNeverThoseOfThePreviousPhoto() async throws {
        let model = await readyModel()
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let a = try photo("a.jpg", in: model), b = try photo("b.jpg", in: model)
        let choice = try catalog.createManualCollection(libraryID: libraryID, name: "Choix", addingPhotoID: a.id)

        model.selectedPhotoID = a.id
        XCTAssertEqual(model.collectionLists.membershipCollectionIDs, [choice.id], "lu tout de suite pour CETTE photo")
        model.selectedPhotoID = b.id
        XCTAssertEqual(model.collectionLists.membershipCollectionIDs, [], "jamais celles de la photo précédente")

        _ = try catalog.addPhoto(b.id, toCollection: choice.id)
        await waitUntil { model.collectionLists.membershipCollectionIDs == [choice.id] }
        XCTAssertEqual(model.collectionLists.membershipCollectionIDs, [choice.id], "suit le catalogue")
        XCTAssertEqual(model.selectedPhotoCollections.map(\.id), [choice.id])
    }

    func testADisplayedManualCollectionDeletedElsewhereGivesTheLibraryBack() async throws {
        let model = await readyModel()
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let a = try photo("a.jpg", in: model)
        let choice = try catalog.createManualCollection(libraryID: libraryID, name: "Choix", addingPhotoID: a.id)
        await waitUntil { model.collectionLists.manualCollections.count == 1 }
        model.selectManualCollection(id: choice.id)
        XCTAssertEqual(model.activeManualCollection?.id, choice.id)
        XCTAssertEqual(model.displayedPhotos.map(\.id), [a.id])

        try catalog.deleteCollection(id: choice.id)
        await waitUntil { model.collectionLists.manualCollections.isEmpty && model.viewScope.activeCollectionID == nil }
        XCTAssertNil(model.viewScope.activeCollectionID, "on ne reste pas sur une portée sans collection")
        XCTAssertNil(model.viewScope.memberPhotoIDs)
        XCTAssertEqual(model.displayedPhotos.count, 2)
    }

    func testViewsObservingTheModelAreToldWhenAListChanges() async throws {
        let model = await readyModel()
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        var changes = 0
        let sink = model.objectWillChange.sink { changes += 1 }
        defer { sink.cancel() }
        _ = try catalog.createSmartCollection(libraryID: libraryID, name: "Arbres", components: ["Arbre"])
        await waitUntil { !model.collectionLists.collections.isEmpty }
        XCTAssertGreaterThan(changes, 0, "les vues qui observent le modèle sont prévenues")
    }
}
