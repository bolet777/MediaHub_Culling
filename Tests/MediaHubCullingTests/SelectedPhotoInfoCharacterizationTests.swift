import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier C1 : caractérisation des mots-clés et personnes de la photo sélectionnée avant leur extraction
/// d'`AppModel`. Jamais l'information d'une sélection précédente, suivi du catalogue pour la photo choisie,
/// rien sans sélection, et les vues qui observent `AppModel` sont prévenues. Dossiers, catalogue et
/// préférences temporaires.
@MainActor
final class SelectedPhotoInfoCharacterizationTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-selected-info-\(UUID().uuidString)")
        preferencesName = "culling-test-selected-info-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-selected-info")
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

    private func names(_ model: AppModel) -> [String] {
        model.selectedKeywordInfo.keywords.map { $0.components.joined(separator: "/") }
    }

    private func photo(_ name: String, in model: AppModel) throws -> Photo {
        try XCTUnwrap(model.photos.first { $0.relativePath == name })
    }

    func testAnotherSelectionNeverShowsThePreviousPhotosInformation() async throws {
        let model = await readyModel()
        let a = try photo("a.jpg", in: model), b = try photo("b.jpg", in: model)
        model.selectedPhotoID = a.id
        await waitUntil { self.names(model) == ["Arbre"] && model.selectedPeopleInfo != .pending }
        XCTAssertEqual(names(model), ["Arbre"])
        XCTAssertNotEqual(model.selectedPeopleInfo, .pending)

        model.selectedPhotoID = b.id
        XCTAssertEqual(model.selectedKeywordInfo, .pending, "pas encore lus pour CETTE photo : rien de la précédente")
        XCTAssertEqual(model.selectedPeopleInfo, .pending)
        await waitUntil { self.names(model) == ["Banc"] }
        XCTAssertEqual(names(model), ["Banc"])

        model.selectedPhotoID = nil
        XCTAssertEqual(model.selectedKeywordInfo, .pending, "sans sélection, rien")
        XCTAssertEqual(model.selectedPeopleInfo, .pending)
    }

    func testTheSelectedPhotoFollowsTheCatalogAndAnUnselectedOneDoesNot() async throws {
        let model = await readyModel()
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let a = try photo("a.jpg", in: model), b = try photo("b.jpg", in: model)
        model.selectedPhotoID = a.id
        await waitUntil { self.names(model) == ["Arbre"] }

        _ = try catalog.createAndAssociateKeyword(rawName: "Chemin", photoIDs: [a.id], libraryID: libraryID)
        await waitUntil { self.names(model).contains("Chemin") }
        XCTAssertEqual(names(model), ["Arbre", "Chemin"], "la photo sélectionnée suit le catalogue")

        _ = try catalog.createAndAssociateKeyword(rawName: "Dune", photoIDs: [b.id], libraryID: libraryID)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(names(model), ["Arbre", "Chemin"], "une autre photo ne change rien")
    }

    func testViewsObservingTheModelAreToldWhenTheSelectedInformationArrives() async throws {
        let model = await readyModel()
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let a = try photo("a.jpg", in: model)
        model.selectedPhotoID = a.id
        await waitUntil { self.names(model) == ["Arbre"] }

        var changes = 0
        let sink = model.objectWillChange.sink { changes += 1 }
        defer { sink.cancel() }
        _ = try catalog.createAndAssociateKeyword(rawName: "Chemin", photoIDs: [a.id], libraryID: libraryID)
        await waitUntil { self.names(model).contains("Chemin") }
        XCTAssertTrue(names(model).contains("Chemin"))
        XCTAssertGreaterThan(changes, 0, "les vues qui observent le modèle sont prévenues")
    }
}
