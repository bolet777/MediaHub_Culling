import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier A2 : caractérisation de la liste des personnes avant son extraction d'`AppModel`. Complète
/// `PeopleModelTests` (liste, repli à huit lignes, changement de bibliothèque) : la vue ouverte suit
/// l'orthographe la plus fréquente, la liste suit le catalogue, et les vues qui observent `AppModel` sont
/// prévenues de chaque changement de la liste. Dossiers, catalogue et préférences temporaires.
@MainActor
final class PeopleListCharacterizationTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-people-list-\(UUID().uuidString)")
        preferencesName = "culling-test-people-list-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-people-list")
        try KeywordFixtures.write(ScopeLibraryFixtures.image(architecture: false, people: ["thomas"]), to: "a.jpg", in: library)
        try KeywordFixtures.write(ScopeLibraryFixtures.image(architecture: false, people: ["thomas", "Lou"]), to: "b.jpg", in: library)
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
        await waitUntil { model.photos.count == 2 && model.libraryRun.activeRun == nil && model.peopleList.people.count == 2 }
        return model
    }

    func testTheOpenPersonFollowsTheMostFrequentSpellingAndTheListFollowsTheCatalog() async throws {
        let model = await readyModel()
        let thomas = try XCTUnwrap(model.peopleList.people.first { $0.displayName == "thomas" })
        XCTAssertEqual(thomas.photoCount, 2)
        model.selectPerson(nameKey: thomas.nameKey, displayName: thomas.displayName)
        XCTAssertEqual(model.viewScope.activePerson?.displayName, "thomas")

        for name in ["c.jpg", "d.jpg", "e.jpg"] {
            try KeywordFixtures.write(ScopeLibraryFixtures.image(architecture: false, people: ["Thomas"]), to: name, in: library)
        }
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.peopleList.people.first { $0.nameKey == thomas.nameKey }?.photoCount == 5 }

        XCTAssertEqual(model.peopleList.people.first { $0.nameKey == thomas.nameKey }?.displayName, "Thomas", "la liste suit le catalogue")
        XCTAssertEqual(model.viewScope.activePerson?.displayName, "Thomas", "la vue ouverte prend l'orthographe la plus fréquente")
        XCTAssertEqual(model.viewScope.activePerson?.nameKey, thomas.nameKey)
        XCTAssertEqual(model.displayedPhotoCount, 5)
    }

    func testAnOpenPersonMissingFromTheListKeepsAZeroRowAtItsSortedPlace() async throws {
        let model = await readyModel()
        let lou = try XCTUnwrap(model.peopleList.people.first { $0.displayName == "Lou" })
        model.selectPerson(nameKey: lou.nameKey, displayName: lou.displayName)

        try KeywordFixtures.write(ScopeLibraryFixtures.image(architecture: false, people: ["thomas"]), to: "b.jpg", in: library)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: library.url("b.jpg").path)
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.peopleList.people.count == 1 }

        XCTAssertEqual(model.peopleList.people.map(\.displayName), ["thomas"])
        XCTAssertEqual(model.peopleList.rows(keeping: model.viewScope.activePerson).map(\.displayName), LibraryPerson.sort(model.peopleList.people + [
            LibraryPerson(nameKey: lou.nameKey, displayName: "Lou", photoCount: 0),
        ]).map(\.displayName))
        XCTAssertEqual(model.peopleList.rows(keeping: model.viewScope.activePerson).first { $0.nameKey == lou.nameKey }?.photoCount, 0)
        XCTAssertEqual(model.peopleList.visibleRows(keeping: model.viewScope.activePerson), model.peopleList.rows(keeping: model.viewScope.activePerson), "moins de huit lignes : toutes visibles")
    }

    func testViewsObservingTheAppModelHearEveryChangeOfTheList() async {
        let model = await readyModel()
        // Liste des mots-clés ouverte : le dépliant ne rend pas le clavier à la grille, seul son propre état change.
        model.openKeywordList()
        let token = model.gridFocusToken
        var count = 0
        let sink = model.objectWillChange.sink { count += 1 }
        defer { sink.cancel() }

        model.togglePeopleList()
        XCTAssertEqual(model.gridFocusToken, token)
        XCTAssertGreaterThan(count, 0, "déplier prévient les vues")
        XCTAssertTrue(model.peopleList.isExpanded)
        count = 0
        model.togglePeopleList()
        XCTAssertGreaterThan(count, 0, "replier prévient les vues")
        XCTAssertFalse(model.peopleList.isExpanded)
    }
}
