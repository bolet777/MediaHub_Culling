import AppKit
import CullingCore
@testable import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 007, T018 et T019 : l'arbre des périodes suit les actualisations, répond d'après le **catalogue** quand le
/// dossier n'est pas disponible, et repart « entier, années repliées » au relancement. Modèle réel, vraie découverte,
/// dossiers et catalogue temporaires. Aucune touche système.
@MainActor
final class PeriodRefreshModelTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var models: [AppModel] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-period-refresh-\(UUID().uuidString)")
        preferencesName = "culling-test-period-refresh-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-period-refresh")
        try PeriodLibraryFixtures.populate(library)
    }

    override func tearDown() async throws {
        models.forEach { $0.shutDown() }
        models = []
        library.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Aides

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func makeModel(folders: FolderAccessing = OpenFolderAccess()) -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: folders, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { KeywordIndexer(catalog: $0) }, chooseFolder: { nil }
        )
        models.append(model)
        return model
    }

    private func readyModel() async -> AppModel {
        let model = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == PeriodLibraryFixtures.photoCount && model.libraryRun.activeRun == nil }
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
        return model
    }

    private func refreshAndWait(_ model: AppModel, expecting count: Int) async {
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.photos.count == count }
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
    }

    private func tree(_ model: AppModel) -> [PeriodExpectedYear] {
        model.periodTree.index.years.map { year in
            PeriodExpectedYear(
                year: year.year, months: year.months.map { PeriodExpectedMonth(month: $0.month, count: $0.count) },
                withoutMonth: year.withoutMonthCount
            )
        }
    }

    private func shown(_ model: AppModel) -> [String] { model.displayedPhotos.map(\.relativePath) }

    // MARK: - Actualisation (SC-006)

    func testARefreshAddsTheNewMonthTheNewYearAndTheNewFileAndKeepsTheViewAndTheFoldState() async throws {
        let model = await readyModel()
        XCTAssertEqual(tree(model), PeriodLibraryFixtures.expectedYears)
        model.selectPeriod(.month(year: 2024, month: 3))
        model.periodTree.toggleYear(2023)
        let selected = try XCTUnwrap(model.photos.first { $0.relativePath == "2024/03/f1.jpg" }).id
        model.selectedPhotoID = selected
        XCTAssertEqual(model.displayedPhotoCount, 8)

        try PeriodLibraryFixtures.addRefreshFiles(library)
        await refreshAndWait(model, expecting: PeriodLibraryFixtures.refreshedPhotoCount)

        XCTAssertEqual(tree(model), PeriodLibraryFixtures.expectedYearsAfterRefresh,
                       "avril 2024 entre mars et novembre, 2025 au-dessus de 2024, mars 9")
        XCTAssertEqual(model.periodTree.index.years.map(\.year), [2160, 2025, 2024, 2023, 2022, 1080])
        XCTAssertEqual(model.periodTree.index.total, 33)
        XCTAssertEqual(model.libraryPhotoCount, 33, "le nombre de l'en-tête")
        XCTAssertEqual(model.periodTree.index.years.map(\.count).reduce(0, +) + model.periodTree.index.outsideCount, 33)
        XCTAssertEqual(model.viewScope.activePeriod, .month(year: 2024, month: 3), "la vue reste ouverte")
        XCTAssertEqual(model.displayedPhotoCount, 9, "mars a un fichier de plus")
        XCTAssertTrue(shown(model).contains("2024/03/nouvelle.jpg"))
        XCTAssertEqual(model.selectedPhotoID, selected, "sa photo est toujours dans la période : sélection conservée")
        XCTAssertEqual(model.periodTree.expandedYears, [2023, 2024], "l'état déplié est conservé")
        XCTAssertFalse(model.arePeriodCountsProvisional, "plus de « … » après l'actualisation")
    }

    func testCountsAreProvisionalWhileARefreshRunsAndNotAfter() async throws {
        let model = await readyModel()
        XCTAssertFalse(model.arePeriodCountsProvisional)
        try PeriodLibraryFixtures.addRefreshFiles(library)
        model.refresh()
        XCTAssertTrue(model.arePeriodCountsProvisional, "pendant l'actualisation : « … »")
        await waitUntil { model.libraryRun.activeRun == nil && model.photos.count == PeriodLibraryFixtures.refreshedPhotoCount }
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
        XCTAssertFalse(model.arePeriodCountsProvisional)
    }

    func testAMonthWhoseFilesAllDisappearLosesItsRowAndAYearWhoseFilesAllDisappearIsForgotten() async throws {
        let model = await readyModel()
        model.periodTree.toggleYear(2022)
        model.periodTree.toggleYear(2023)
        XCTAssertEqual(model.periodTree.expandedYears, [2022, 2023])
        try FileManager.default.removeItem(at: library.url("2024/11/n1.jpg"))
        for name in ["noel-1.jpg", "noel-2.jpg"] { try FileManager.default.removeItem(at: library.url("2022/12/\(name)")) }
        await refreshAndWait(model, expecting: 26)

        let year2024 = try XCTUnwrap(model.periodTree.index.years.first { $0.year == 2024 })
        XCTAssertEqual(year2024.months.map(\.month), [3], "novembre 2024 n'a plus de ligne")
        XCTAssertNil(model.periodTree.index.years.first { $0.year == 2022 }, "2022 n'a plus de photo : plus de ligne")
        XCTAssertEqual(model.periodTree.expandedYears, [2023], "une année disparue est oubliée de l'état déplié")
        XCTAssertEqual(model.periodTree.index.years.map(\.count).reduce(0, +) + model.periodTree.index.outsideCount, 26)
    }

    func testAPeriodThatBecomesEmptyStaysOpenWithItsMessageAndLeavesOnlyByTheUser() async throws {
        let model = await readyModel()
        model.selectPeriod(.month(year: 2024, month: 11))
        model.selectedPhotoID = try XCTUnwrap(model.displayedPhotos.first).id
        try FileManager.default.removeItem(at: library.url("2024/11/n1.jpg"))
        await refreshAndWait(model, expecting: 28)

        XCTAssertEqual(model.viewScope.activePeriod, .month(year: 2024, month: 11), "la vue ne se ferme jamais seule")
        XCTAssertEqual(model.displayedPhotoCount, 0)
        XCTAssertNil(model.selectedPhotoID, "sa photo est sortie : sélection vidée, aucune autre choisie")
        XCTAssertEqual(PeriodText.emptyTitle, "Aucune photo dans cette période.")
        XCTAssertEqual(model.libraryPhotoCount, 28)
        model.leavePeriod()
        XCTAssertNil(model.viewScope.activePeriod)
        XCTAssertEqual(model.displayedPhotoCount, 28, "« Toute la bibliothèque »")
    }

    func testARefreshWithoutChangeLeavesTheTreeAndTheViewIdentical() async throws {
        let model = await readyModel()
        model.selectPeriod(.year(2023))
        let before = tree(model)
        let shownBefore = shown(model)
        await refreshAndWait(model, expecting: PeriodLibraryFixtures.photoCount)
        XCTAssertEqual(tree(model), before)
        XCTAssertEqual(shown(model), shownBefore)
        XCTAssertEqual(model.viewScope.activePeriod, .year(2023))
    }

    // MARK: - Dossier non disponible (SC-004)

    func testAnAbsentFolderStillAnswersEveryRowFromTheCatalogWithoutReadingAnyFile() async throws {
        let first = await readyModel()
        let treeBefore = tree(first)
        let outsideBefore = first.periodTree.index.outsideCount
        first.shutDown()
        // Le dossier de photos disparaît vraiment : aucun fichier ne peut être lu.
        library.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.root.path))

        let second = makeModel(folders: AbsentFolderAccess())
        await second.start()?.value
        await waitUntil { second.selectedLibrary?.state == .missing && second.photos.count == PeriodLibraryFixtures.photoCount }
        XCTAssertEqual(second.selectedLibrary?.state, .missing)
        XCTAssertTrue(second.hasPeriodTree, "l'arbre reste, d'après le catalogue")
        XCTAssertEqual(tree(second), treeBefore, "mêmes nombres qu'avec le dossier")
        XCTAssertEqual(second.periodTree.index.outsideCount, outsideBefore)
        XCTAssertEqual(second.libraryPhotoCount, 29)
        XCTAssertNil(second.notice)
        XCTAssertNil(second.keywordError)

        // Chaque ligne répond, avec ses photos « indisponibles », sans en retirer aucune.
        for year in second.periodTree.index.years {
            second.selectPeriod(.year(year.year))
            XCTAssertEqual(second.displayedPhotoCount, year.count, "\(year.year)")
            for month in year.months {
                second.selectPeriod(.month(year: year.year, month: month.month))
                XCTAssertEqual(second.displayedPhotoCount, month.count)
            }
            if year.withoutMonthCount > 0 {
                second.selectPeriod(.yearWithoutMonth(year.year))
                XCTAssertEqual(second.displayedPhotoCount, year.withoutMonthCount)
            }
        }
        second.selectPeriod(.outside)
        XCTAssertEqual(second.displayedPhotoCount, outsideBefore)
        second.leavePeriod()
        XCTAssertEqual(second.displayedPhotoCount, 29, "aucune photo retirée")
        XCTAssertNil(second.keywordError)
        XCTAssertNil(second.notice)
    }

    // MARK: - Relancement

    func testARelaunchOnTheSameCatalogStartsWithTheWholeLibraryAndFoldedYearsAndKeepsEveryDecision() async throws {
        let first = await readyModel()
        first.selectPeriod(.month(year: 2024, month: 3))
        first.selectedPhotoID = try XCTUnwrap(first.displayedPhotos.first).id
        first.decide(.keep)
        await waitUntil { first.decisionState.decisions.count == 1 }
        first.periodTree.toggleYear(2023)
        XCTAssertEqual(first.decisionState.decisions.count, 1)
        let decided = try XCTUnwrap(first.decisionState.decisions.keys.first)
        first.shutDown()

        let second = makeModel()
        await second.start()?.value
        await waitUntil { second.photos.count == PeriodLibraryFixtures.photoCount }
        XCTAssertNil(second.viewScope.activePeriod, "la période n'est pas conservée au relancement")
        XCTAssertEqual(second.displayedPhotoCount, 29, "la bibliothèque entière")
        XCTAssertTrue(second.hasPeriodTree, "l'arbre est présent")
        XCTAssertTrue(second.periodTree.expandedYears.isEmpty, "années repliées")
        XCTAssertFalse(second.periodTree.isCollapsed)
        XCTAssertEqual(tree(second), PeriodLibraryFixtures.expectedYears)
        await waitUntil { second.decisionState.decisions[decided] == .keep }
        XCTAssertEqual(second.decisionState.decisions[decided], .keep, "les décisions sont là")
    }
}

/// Dossier introuvable : la bibliothèque est « absente », ses photos restent listées d'après le catalogue.
private struct AbsentFolderAccess: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant { try OpenFolderAccess().makeGrant(for: url) }
    func open(_ library: Bibliotheque) -> FolderAccessOutcome { .unavailable(.missing) }
}
