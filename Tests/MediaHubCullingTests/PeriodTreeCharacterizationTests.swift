import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier A3 : caractérisation de l'arbre des périodes avant son extraction d'`AppModel`. Complète
/// `PeriodModelTests` et `PeriodRefreshModelTests` : une relance de la même bibliothèque garde le dépliage,
/// le retrait de la dernière bibliothèque vide l'arbre, une période choisie déplie son année et l'arbre,
/// et les vues qui observent `AppModel` entendent chaque changement de l'arbre. Dossiers, catalogue et
/// préférences temporaires.
@MainActor
final class PeriodTreeCharacterizationTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-period-tree-\(UUID().uuidString)")
        preferencesName = "culling-test-period-tree-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-period-tree")
        try PeriodLibraryFixtures.populate(library)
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
        await waitUntil {
            model.photos.count == PeriodLibraryFixtures.photoCount && model.libraryRun.activeRun == nil
                && model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle
        }
        return model
    }

    func testRestartingTheSameLibraryKeepsTheFoldStateAndRebuildsTheSameTree() async throws {
        let model = await readyModel()
        let years = model.periodTree.index.years.map(\.year)
        model.periodTree.toggleYear(2023)
        model.periodTree.toggleCollapsed()
        let id = try XCTUnwrap(model.selectedLibraryID)

        model.select(libraryID: id, restart: true)
        XCTAssertEqual(model.periodTree.index, .empty, "l'arbre est vidé avec les photos pendant la relance")
        XCTAssertTrue(model.periodTree.isYearExpanded(2023), "une relance de la même bibliothèque garde le dépliage")
        XCTAssertTrue(model.periodTree.isCollapsed)
        await waitUntil { model.photos.count == PeriodLibraryFixtures.photoCount && model.libraryRun.activeRun == nil }
        XCTAssertEqual(model.periodTree.index.years.map(\.year), years)
        XCTAssertTrue(model.hasPeriodTree)
        XCTAssertEqual(model.periodTree.expandedYears, [2023])
    }

    func testChoosingAPeriodExpandsItsYearAndShowsTheTree() async throws {
        let model = await readyModel()
        model.periodTree.toggleCollapsed()
        XCTAssertTrue(model.periodTree.isCollapsed)
        model.selectPeriod(.yearWithoutMonth(2023))
        XCTAssertEqual(model.periodTree.expandedYears, [2023])
        XCTAssertFalse(model.periodTree.isCollapsed, "choisir une période montre l'arbre")

        model.periodTree.toggleCollapsed()
        model.selectPeriod(.outside)
        XCTAssertEqual(model.periodTree.expandedYears, [2023], "« hors structure » ne déplie aucune année")
        XCTAssertFalse(model.periodTree.isCollapsed)
    }

    func testWithdrawingTheOnlyLibraryEmptiesTheTree() async throws {
        let model = await readyModel()
        model.periodTree.toggleYear(2024)
        model.periodTree.toggleCollapsed()
        let id = try XCTUnwrap(model.selectedLibraryID)
        model.requestLibraryWithdrawal(id: id)
        model.confirmLibraryWithdrawal()
        await waitUntil { model.selectedLibraryID == nil }

        XCTAssertNil(model.selectedLibraryID)
        XCTAssertEqual(model.periodTree.index, .empty)
        XCTAssertTrue(model.periodTree.expandedYears.isEmpty)
        XCTAssertFalse(model.periodTree.isCollapsed)
        XCTAssertFalse(model.hasPeriodTree)
    }

    func testViewsObservingTheAppModelHearEveryChangeOfTheTree() async {
        let model = await readyModel()
        let token = model.gridFocusToken
        var count = 0
        let sink = model.objectWillChange.sink { count += 1 }
        defer { sink.cancel() }

        model.periodTree.toggleYear(2024)
        XCTAssertGreaterThan(count, 0, "déplier une année prévient les vues")
        count = 0
        model.periodTree.toggleCollapsed()
        XCTAssertGreaterThan(count, 0, "replier l'arbre prévient les vues")
        XCTAssertEqual(model.gridFocusToken, token, "ni l'un ni l'autre ne déplace le clavier")
    }
}
