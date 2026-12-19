import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier A1 : caractérisation de la liste des mots-clés avant son extraction d'`AppModel`.
/// Complète `KeywordFilterTests` (liste, recherche, focus) : la liste suit le catalogue tant qu'elle est
/// ouverte, l'ouverture par le panneau ne prend pas le clavier, et les vues qui observent `AppModel` sont
/// prévenues de chaque changement de la liste. Dossiers, catalogue et préférences temporaires.
@MainActor
final class KeywordListCharacterizationTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-keyword-list-\(UUID().uuidString)")
        preferencesName = "culling-test-keyword-list-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-keyword-list")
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

    func testTheOpenListFollowsTheCatalogAndTheClosedListDoesNot() async throws {
        let model = await readyModel()
        let catalog = try XCTUnwrap(model.catalog)
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        model.openKeywordList()
        await waitUntil { model.keywordList.keywords.map(\.displayText) == ["Arbre", "Banc"] }
        XCTAssertEqual(model.keywordList.keywords.map(\.displayText), ["Arbre", "Banc"])

        let photoID = try XCTUnwrap(model.photos.first?.id)
        _ = try catalog.createAndAssociateKeyword(rawName: "Chemin", photoIDs: [photoID], libraryID: libraryID)
        await waitUntil { model.keywordList.keywords.contains { $0.displayText == "Chemin" } }
        XCTAssertTrue(model.keywordList.keywords.contains { $0.displayText == "Chemin" }, "la liste ouverte suit le catalogue")

        model.closeKeywordList()
        _ = try catalog.createAndAssociateKeyword(rawName: "Dune", photoIDs: [photoID], libraryID: libraryID)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(model.keywordList.keywords, [], "la liste fermée n'est plus lue")
        XCTAssertFalse(model.keywordList.isOpen)
    }

    func testOpeningFromThePanelDoesNotTakeTheKeyboardAndReleasingDoesNotGiveItBack() async {
        let model = await readyModel()
        var token = model.gridFocusToken
        model.loadKeywordList()
        XCTAssertTrue(model.keywordList.isOpen)
        XCTAssertFalse(model.keywordList.keywords.isEmpty)
        XCTAssertEqual(model.gridFocusToken, token, "le panneau garde le clavier")

        model.keywordList.setSearchText("arb")
        model.loadKeywordList()
        XCTAssertEqual(model.keywordList.searchText, "arb", "déjà ouverte : rien n'est relu")

        token = model.gridFocusToken
        model.keywordList.release()
        XCTAssertFalse(model.keywordList.isOpen)
        XCTAssertEqual(model.keywordList.keywords, [])
        XCTAssertEqual(model.keywordList.searchText, "")
        XCTAssertEqual(model.gridFocusToken, token, "rendre la liste au panneau ne prend pas le clavier")
    }

    func testToggleOpensThenClosesAndClosingTwiceDoesNothing() async {
        let model = await readyModel()
        model.toggleKeywordList()
        XCTAssertTrue(model.keywordList.isOpen)
        model.toggleKeywordList()
        XCTAssertFalse(model.keywordList.isOpen)
        let token = model.gridFocusToken
        model.closeKeywordList()
        XCTAssertEqual(model.gridFocusToken, token, "liste déjà fermée : aucun effet")
    }

    func testViewsObservingTheAppModelHearEveryChangeOfTheList() async {
        let model = await readyModel()
        var count = 0
        let sink = model.objectWillChange.sink { count += 1 }
        defer { sink.cancel() }

        model.openKeywordList()
        XCTAssertGreaterThan(count, 0, "ouvrir la liste prévient les vues")
        count = 0
        model.keywordList.setSearchText("b")
        XCTAssertGreaterThan(count, 0, "la recherche prévient les vues")
        count = 0
        model.closeKeywordList()
        XCTAssertGreaterThan(count, 0, "fermer la liste prévient les vues")
    }
}
