import AppKit
import Combine
import CullingCore
@testable import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 007, T010 et T016 : l'arbre des périodes et la vue d'une période, sur le **modèle réel** (vrai indexeur,
/// vraie découverte, catalogue et dossiers temporaires). Aucune touche système, aucune bibliothèque réelle.
///
/// Les listes de photos attendues sont écrites **à la main** (pas recalculées avec les règles du code testé).
@MainActor
final class PeriodModelTests: XCTestCase {
    private var created: [TemporaryLibrary] = []
    private var supports: [URL] = []
    private var models: [AppModel] = []
    private var preferenceNames: [String] = []
    private var cancellables: [AnyCancellable] = []

    override func setUp() async throws {
        _ = NSApplication.shared
    }

    override func tearDown() async throws {
        cancellables = []
        models.forEach { $0.shutDown() }
        models = []
        created.forEach { $0.remove() }
        created = []
        supports.forEach { try? FileManager.default.removeItem(at: $0) }
        supports = []
        preferenceNames.forEach { UserDefaults().removePersistentDomain(forName: $0) }
        preferenceNames = []
    }

    // MARK: - Aides

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func settled(_ model: AppModel) async {
        await waitUntil { model.libraryRun.activeRun == nil && model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
    }

    struct Rig {
        let model: AppModel
        let library: TemporaryLibrary
        let catalogFile: URL
    }

    private func makeModel() -> (AppModel, URL) {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-period-model-\(UUID().uuidString)")
        supports.append(support)
        let preferences = "culling-test-period-\(UUID().uuidString)"
        preferenceNames.append(preferences)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { KeywordIndexer(catalog: $0) }, chooseFolder: { nil }
        )
        models.append(model)
        return (model, support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName))
    }

    /// La bibliothèque de référence (29 photos), lue et prête.
    private func makeRig() async throws -> Rig {
        let library = try TemporaryLibrary(prefix: "culling-period-model")
        created.append(library)
        try PeriodLibraryFixtures.populate(library)
        let (model, catalogFile) = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == PeriodLibraryFixtures.photoCount && model.libraryRun.activeRun == nil }
        await settled(model)
        XCTAssertEqual(model.photos.count, PeriodLibraryFixtures.photoCount)
        return Rig(model: model, library: library, catalogFile: catalogFile)
    }

    private func photoID(_ path: String, in model: AppModel) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    private func shown(_ model: AppModel) -> [String] { model.displayedPhotos.map(\.relativePath) }

    private func inLibraryOrder(_ paths: [String]) -> [String] { PeriodLibraryFixtures.libraryOrder(paths) }

    /// Ce que chaque ligne de l'arbre doit montrer, **écrit à la main**.
    private let march2024 = (1 ... 3).map { "2024/03/Export/Retouchees/r\($0).jpg" } + (1 ... 5).map { "2024/03/f\($0).jpg" }
    private let november2024 = ["2024/11/n1.jpg"]
    private let noMonth2024 = ["2024/Divers/d1.jpg", "2024/racine.jpg"]
    private let january2023 = ["2023/01/a.jpg", "2023/01/b.png", "2023/01/c.tiff"]
    private let july2023 = ["2023/07/Mariage/m1.jpg", "2023/07/Mariage/m2.jpg", "2023/07/p1.jpg", "2023/07/p2.jpg", "2023/07/p3.jpg", "2023/07/p4.jpg"]
    private let noMonth2023 = ["2023/13/mois-invalide.jpg", "2023/3/un-chiffre.jpg"]
    private let december2022 = ["2022/12/noel-1.jpg", "2022/12/noel-2.jpg"]
    private let outside = ["2024-05/autre-forme.jpg", "Archive/2021/05/ancien.jpg", "vrac.jpg"]

    private var allRows: [(selection: PeriodSelection, paths: [String])] {
        [
            (.year(2160), ["2160/ecran.jpg"]), (.yearWithoutMonth(2160), ["2160/ecran.jpg"]),
            (.year(2024), march2024 + november2024 + noMonth2024),
            (.month(year: 2024, month: 3), march2024), (.month(year: 2024, month: 11), november2024),
            (.yearWithoutMonth(2024), noMonth2024),
            (.year(2023), january2023 + july2023 + noMonth2023),
            (.month(year: 2023, month: 1), january2023), (.month(year: 2023, month: 7), july2023),
            (.yearWithoutMonth(2023), noMonth2023),
            (.year(2022), december2022), (.month(year: 2022, month: 12), december2022),
            (.year(1080), ["1080/video-1080.jpg"]), (.yearWithoutMonth(1080), ["1080/video-1080.jpg"]),
            (.outside, outside),
        ]
    }

    // MARK: - L'arbre et ses nombres

    func testTheTreeAndItsNumbersMatchTheReferenceLibrary() async throws {
        let rig = try await makeRig()
        let model = rig.model
        XCTAssertTrue(model.hasPeriodTree)
        XCTAssertNil(model.viewScope.activePeriod, "au départ : la bibliothèque entière")
        XCTAssertTrue(model.periodTree.expandedYears.isEmpty, "années repliées au premier affichage")
        XCTAssertFalse(model.periodTree.isCollapsed, "l'arbre est présent")
        let tree = model.periodTree.index.years.map { year in
            PeriodExpectedYear(
                year: year.year, months: year.months.map { PeriodExpectedMonth(month: $0.month, count: $0.count) },
                withoutMonth: year.withoutMonthCount
            )
        }
        XCTAssertEqual(tree, PeriodLibraryFixtures.expectedYears, "années de la plus récente à la plus ancienne, mois croissants")
        XCTAssertEqual(model.periodTree.index.outsideCount, PeriodLibraryFixtures.expectedOutside)
        XCTAssertEqual(model.periodTree.index.years.map(\.year), [2160, 2024, 2023, 2022, 1080])
        XCTAssertFalse(model.arePeriodCountsProvisional, "la lecture est finie : plus de « … »")
    }

    func testCountsAddUpAndAreExclusive() async throws {
        let model = try await makeRig().model
        let index = model.periodTree.index
        XCTAssertEqual(index.years.map(\.count).reduce(0, +) + index.outsideCount, model.libraryPhotoCount,
                       "années + hors structure = le nombre de l'en-tête")
        XCTAssertEqual(index.total, model.photos.count)
        for year in index.years {
            XCTAssertEqual(year.months.map(\.count).reduce(0, +) + year.withoutMonthCount, year.count, "\(year.year) : mois + sans mois")
            XCTAssertFalse(year.months.contains { $0.count == 0 }, "aucune ligne à zéro")
        }
        // Exclusivité : chaque photo est dans exactement une période « feuille » (un mois, un « sans mois » ou hors structure).
        var seen: [String: Int] = [:]
        for year in index.years {
            for month in year.months {
                model.selectPeriod(.month(year: year.year, month: month.month))
                shown(model).forEach { seen[$0, default: 0] += 1 }
            }
            model.selectPeriod(.yearWithoutMonth(year.year))
            shown(model).forEach { seen[$0, default: 0] += 1 }
        }
        model.selectPeriod(.outside)
        shown(model).forEach { seen[$0, default: 0] += 1 }
        XCTAssertEqual(seen.count, PeriodLibraryFixtures.photoCount, "aucune photo cachée")
        XCTAssertTrue(seen.values.allSatisfy { $0 == 1 }, "aucune photo comptée deux fois")
    }

    // MARK: - Chaque ligne : ligne = barre = grille

    func testEveryRowRowEqualsBarEqualsGridWithExactContentInLibraryOrder() async throws {
        let model = try await makeRig().model
        for row in allRows {
            model.selectPeriod(row.selection)
            XCTAssertEqual(model.viewScope.activePeriod, row.selection, "\(row.selection)")
            XCTAssertEqual(shown(model), inLibraryOrder(row.paths), "\(row.selection) : exactement ses photos, dans l'ordre de la bibliothèque")
            XCTAssertEqual(model.displayedPhotoCount, row.paths.count, "\(row.selection) : la grille")
            XCTAssertEqual(model.periodTree.index.count(of: row.selection), row.paths.count, "\(row.selection) : la ligne de l'arbre")
            XCTAssertEqual(
                PeriodText.bar(row.selection, shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: false),
                "Période (dossiers) : \(PeriodText.name(row.selection)) · \(Format.photoCount(row.paths.count)) sur 29",
                "\(row.selection) : la barre"
            )
            // Une seule vue : rien d'une autre vue n'est actif.
            XCTAssertNil(model.viewScope.keywordFilter)
            XCTAssertNil(model.viewScope.activeCollectionID)
            XCTAssertNil(model.activeManualCollection)
            XCTAssertNil(model.viewScope.activePerson)
            XCTAssertEqual(model.libraryPhotoCount, 29, "N reste celui de la bibliothèque")
        }
    }

    func testDeepSubfoldersBelongToTheirMonthAndInvalidPathsToTheirYearOrOutside() async throws {
        let model = try await makeRig().model
        model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertTrue(shown(model).contains("2024/03/Export/Retouchees/r2.jpg"), "un sous-dossier profond est dans le mois")
        model.selectPeriod(.yearWithoutMonth(2023))
        XCTAssertEqual(Set(shown(model)), ["2023/13/mois-invalide.jpg", "2023/3/un-chiffre.jpg"], "mois 13 et mois à un chiffre : « Sans mois »")
        model.selectPeriod(.outside)
        XCTAssertEqual(Set(shown(model)), Set(outside), "AAAA-MM, Archive/2021/05 et la racine : hors structure")
        model.selectPeriod(.year(2160))
        XCTAssertEqual(shown(model), ["2160/ecran.jpg"], "2160 est un nom de dossier de quatre chiffres : une année")
    }

    func testNoRowForAnEmptyFolderNorForUnsupportedFiles() async throws {
        let model = try await makeRig().model
        XCTAssertNil(model.periodTree.index.years.first { $0.year == 2023 }?.months.first { $0.month == 9 }, "2023/09 est vide")
        XCTAssertNil(model.periodTree.index.years.first { $0.year == 2024 }?.months.first { $0.month == 6 }, "2024/06 : fichiers non pris en charge")
    }

    // MARK: - Sélection, aperçu, focus

    func testTheSelectionIsKeptIfItsPhotoIsInThePeriodAndClearedOtherwiseNeverMoved() async throws {
        let model = try await makeRig().model
        model.selectPeriod(.month(year: 2023, month: 7))
        model.selectedPhotoID = try photoID("2023/07/p2.jpg", in: model)
        model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertNil(model.selectedPhotoID, "la photo de juillet 2023 n'est pas dans mars 2024 : sélection vidée, pas déplacée")

        model.selectedPhotoID = try photoID("2024/03/f2.jpg", in: model)
        model.selectPeriod(.year(2024))
        XCTAssertEqual(model.selectedPhotoID, try photoID("2024/03/f2.jpg", in: model), "la photo est aussi dans l'année : conservée")
        model.leavePeriod()
        XCTAssertEqual(model.selectedPhotoID, try photoID("2024/03/f2.jpg", in: model), "conservée à la sortie")
        XCTAssertEqual(model.displayedPhotos.count, 29)
    }

    func testChoosingTheSamePeriodAgainChangesNothingAndDoesNotMoveTheKeyboard() async throws {
        let model = try await makeRig().model
        model.selectPeriod(.month(year: 2024, month: 3))
        model.selectedPhotoID = try photoID("2024/03/f1.jpg", in: model)
        let token = model.gridFocusToken
        var emitted = 0
        cancellables.append(model.$displayedPhotos.dropFirst().sink { _ in emitted += 1 })
        model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertEqual(emitted, 0, "aucune grille publiée")
        XCTAssertEqual(model.gridFocusToken, token, "aucun saut de focus")
        XCTAssertEqual(model.selectedPhotoID, try photoID("2024/03/f1.jpg", in: model))
    }

    func testChoosingAPeriodPublishesTheGridOnceAndGivesTheKeyboardBack() async throws {
        let model = try await makeRig().model
        var emitted: [[String]] = []
        cancellables.append(model.$displayedPhotos.dropFirst().sink { emitted.append($0.map(\.relativePath)) })
        let token = model.gridFocusToken
        model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertEqual(emitted, [inLibraryOrder(march2024)], "une seule grille, jamais une grille intermédiaire")
        XCTAssertGreaterThan(model.gridFocusToken, token)
    }

    func testFoldingAndExpandingNeverChangeTheViewTheSelectionOrTheKeyboard() async throws {
        let model = try await makeRig().model
        model.selectPeriod(.month(year: 2024, month: 3))
        model.selectedPhotoID = try photoID("2024/03/f3.jpg", in: model)
        XCTAssertTrue(model.periodTree.isYearExpanded(2024), "l'année de la période affichée est dépliée")
        let token = model.gridFocusToken
        let before = shown(model)
        model.periodTree.toggleYear(2023)
        XCTAssertTrue(model.periodTree.isYearExpanded(2023))
        model.periodTree.toggleYear(2024)
        XCTAssertFalse(model.periodTree.isYearExpanded(2024))
        model.periodTree.toggleCollapsed()
        XCTAssertTrue(model.periodTree.isCollapsed)
        model.periodTree.toggleCollapsed()
        XCTAssertFalse(model.periodTree.isCollapsed)
        XCTAssertEqual(model.viewScope.activePeriod, .month(year: 2024, month: 3), "la vue n'a pas changé")
        XCTAssertEqual(shown(model), before)
        XCTAssertEqual(model.selectedPhotoID, try photoID("2024/03/f3.jpg", in: model))
        XCTAssertEqual(model.gridFocusToken, token, "un simple dépliage ne déplace pas le focus")
    }

    // MARK: - Sorties

    func testEveryExitReturnsTheWholeLibraryAndASimpleFilterIsNotTouchedByLeavingACollection() async throws {
        let model = try await makeRig().model
        let exits: [(String, (AppModel) -> Void)] = [
            ("leavePeriod", { $0.leavePeriod() }),
            ("leaveCollection (ligne de la bibliothèque)", { $0.leaveCollection() }),
            ("clearKeywordFilter", { $0.clearKeywordFilter() }),
        ]
        for exit in exits {
            model.selectPeriod(.month(year: 2024, month: 3))
            model.selectedPhotoID = try photoID("2024/03/f1.jpg", in: model)
            let token = model.gridFocusToken
            exit.1(model)
            XCTAssertNil(model.viewScope.activePeriod, exit.0)
            XCTAssertEqual(shown(model), inLibraryOrder(PeriodLibraryFixtures.photoPaths), "\(exit.0) : la bibliothèque entière")
            XCTAssertEqual(model.selectedPhotoID, try photoID("2024/03/f1.jpg", in: model), "\(exit.0) : sélection conservée")
            XCTAssertGreaterThan(model.gridFocusToken, token, "\(exit.0) : le clavier revient à la grille")
            model.selectedPhotoID = nil
        }
        // Sans période : rien à quitter, rien ne bouge.
        let token = model.gridFocusToken
        model.leavePeriod()
        XCTAssertEqual(model.gridFocusToken, token)

        // Un simple filtre n'est pas une période : « quitter la collection » ne le touche pas.
        let key = KeywordNormalization.key(of: ["Architecture"])
        model.applyKeywordFilter(pathKey: key, components: ["Architecture"])
        model.leaveCollection()
        model.leavePeriod()
        XCTAssertNotNil(model.viewScope.keywordFilter, "un simple filtre n'est pas touché par la sortie d'une période ni d'une collection")
    }

    // MARK: - Changement de bibliothèque, aucune écriture

    func testSwitchingLibraryClearsThePeriodAndFoldsTheTreeOfTheNewOne() async throws {
        let rig = try await makeRig()
        let model = rig.model
        let other = try TemporaryLibrary(prefix: "culling-period-other")
        created.append(other)
        try other.addImage("2020/05/x.jpg", format: .jpeg, width: 16, height: 12)
        try other.addImage("2020/05/y.jpg", format: .jpeg, width: 16, height: 12)
        await model.add(folder: other.root)
        await waitUntil { model.photos.count == 2 && model.libraryRun.activeRun == nil }
        await settled(model)
        XCTAssertEqual(model.periodTree.index.years.map(\.year), [2020], "l'arbre de la nouvelle bibliothèque")
        XCTAssertTrue(model.periodTree.expandedYears.isEmpty)

        let firstID = try XCTUnwrap(model.libraryList.libraries.first { $0.name == rig.library.root.lastPathComponent }).id
        model.select(libraryID: firstID)
        await waitUntil { model.photos.count == PeriodLibraryFixtures.photoCount }
        model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertTrue(model.periodTree.isYearExpanded(2024))
        model.periodTree.toggleCollapsed()

        let otherID = try XCTUnwrap(model.libraryList.libraries.first { $0.id != firstID }).id
        model.select(libraryID: otherID)
        XCTAssertNil(model.viewScope.activePeriod, "la période n'est pas conservée pour une autre bibliothèque")
        XCTAssertTrue(model.periodTree.expandedYears.isEmpty, "années repliées")
        XCTAssertFalse(model.periodTree.isCollapsed, "l'arbre de la nouvelle bibliothèque est montré")
        await waitUntil { model.photos.count == 2 }
        XCTAssertEqual(model.displayedPhotoCount, 2)

        model.select(libraryID: firstID)
        await waitUntil { model.photos.count == PeriodLibraryFixtures.photoCount }
        XCTAssertNil(model.viewScope.activePeriod, "ni au retour")
        XCTAssertEqual(model.displayedPhotoCount, 29)
    }

    func testBuildingExpandingChoosingAndLeavingWriteNothingInTheCatalogNorTheFolder() async throws {
        let rig = try await makeRig()
        let model = rig.model
        func dumpCatalog() throws -> [String: [[String]]] {
            let names = try TestCatalog.rawQuery(
                "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name", at: rig.catalogFile
            ).map { $0[0] }
            var result: [String: [[String]]] = [:]
            for table in names { 
                result[table] = try TestCatalog.rawQuery("SELECT * FROM \"\(table)\"", at: rig.catalogFile)
                    .sorted { $0.joined(separator: "\u{1F}") < $1.joined(separator: "\u{1F}") }
            }
            return result
        }
        let tablesBefore = try dumpCatalog()
        let folderBefore = try rig.library.snapshot()
        XCTAssertFalse(tablesBefore.isEmpty)
        for row in allRows { model.selectPeriod(row.selection) }
        model.periodTree.toggleYear(2023)
        model.periodTree.toggleCollapsed()
        model.periodTree.toggleCollapsed()
        model.leavePeriod()
        XCTAssertEqual(try dumpCatalog(), tablesBefore, "aucune table du catalogue n'a changé")
        XCTAssertEqual(try rig.library.snapshot(), folderBefore, "le dossier de photos est identique")
    }

    // MARK: - Textes

    func testTextsNeverTalkAboutTheShootingDate() {
        var texts = [
            PeriodText.outsideTitle, PeriodText.withoutMonthTitle, PeriodText.leave, PeriodText.emptyTitle,
            PeriodText.treeHelp, PeriodText.catalogHelp, PeriodText.leftAnnouncement(total: 29),
            PeriodText.libraryLabel(name: "Photos", count: 29, collapsed: false, provisional: false),
            PeriodText.libraryChevronLabel(collapsed: true), PeriodText.yearChevronLabel(year: 2024, expanded: false),
            PeriodText.yearLabel(year: 2024, count: 11, expanded: true, selected: true, provisional: false),
            PeriodText.monthLabel(year: 2024, month: 3, count: 8, selected: false, provisional: true),
            PeriodText.withoutMonthLabel(year: 2024, count: 2, selected: false, provisional: false),
            PeriodText.outsideLabel(count: 3, selected: false, provisional: false),
        ]
        for selection in [PeriodSelection.year(2024), .month(year: 2024, month: 3), .yearWithoutMonth(2024), .outside] {
            texts += [
                PeriodText.bar(selection, shown: 8, total: 29, partial: true), PeriodText.tooltip(selection),
                PeriodText.barAccessibility(selection, shown: 8, total: 29, partial: false),
                PeriodText.announcement(selection, shown: 8, total: 29),
            ]
        }
        for text in texts {
            for forbidden in ["prise le", "daté", "date de la photo", "prise du"] {
                XCTAssertFalse(text.lowercased().contains(forbidden), "« \(text) » ne doit pas contenir « \(forbidden) »")
            }
        }
    }

    func testTheTextsOfTheContract() {
        XCTAssertEqual(PeriodText.monthNames.count, 12)
        XCTAssertEqual(PeriodText.monthName(1), "Janvier")
        XCTAssertEqual(PeriodText.monthName(8), "Août")
        XCTAssertEqual(PeriodText.monthName(12), "Décembre")
        XCTAssertEqual(PeriodText.bar(.month(year: 2024, month: 3), shown: 8, total: 29, partial: false), "Période (dossiers) : mars 2024 · 8 photos sur 29")
        XCTAssertEqual(PeriodText.bar(.year(2024), shown: 11, total: 29, partial: false), "Période (dossiers) : 2024 · 11 photos sur 29")
        XCTAssertEqual(PeriodText.bar(.yearWithoutMonth(2024), shown: 2, total: 29, partial: false), "Période (dossiers) : 2024, sans mois · 2 photos sur 29")
        XCTAssertEqual(PeriodText.bar(.outside, shown: 3, total: 29, partial: false), "Période (dossiers) : hors structure · 3 photos sur 29")
        XCTAssertEqual(PeriodText.bar(.outside, shown: 3, total: 29, partial: true), "Période (dossiers) : hors structure · 3 photos sur 29 · résultat partiel, lecture en cours")
        XCTAssertEqual(PeriodText.announcement(.month(year: 2024, month: 3), shown: 8, total: 29), "Période mars 2024. 8 photos sur 29.")
        XCTAssertEqual(PeriodText.leftAnnouncement(total: 29), "Période quittée. 29 photos.")
        XCTAssertEqual(PeriodText.count(1234, provisional: false), "1\u{202F}234")
        XCTAssertEqual(PeriodText.count(6, provisional: true), "6…")
        XCTAssertEqual(PeriodText.yearLabel(year: 2024, count: 11, expanded: false, selected: false, provisional: false), "2024, 11 photos, repliée")
        XCTAssertEqual(PeriodText.yearLabel(year: 2024, count: 11, expanded: true, selected: true, provisional: false), "2024, 11 photos, dépliée, sélectionnée")
        XCTAssertEqual(PeriodText.monthLabel(year: 2024, month: 3, count: 8, selected: false, provisional: false), "Mars 2024, 8 photos")
        XCTAssertEqual(PeriodText.withoutMonthLabel(year: 2024, count: 2, selected: false, provisional: false), "2024, sans mois, 2 photos")
        XCTAssertEqual(PeriodText.outsideLabel(count: 5, selected: false, provisional: false), "Hors structure, 5 photos")
        XCTAssertEqual(PeriodText.monthLabel(year: 2024, month: 3, count: 8, selected: false, provisional: true), "Mars 2024, nombre provisoire")
        XCTAssertEqual(PeriodText.libraryLabel(name: "Photos", count: 29, collapsed: false, provisional: false), "Bibliothèque Photos, 29 photos, arbre des périodes déplié")
        XCTAssertEqual(PeriodText.yearChevronLabel(year: 2024, expanded: false), "Déplier 2024")
        XCTAssertEqual(PeriodText.yearChevronLabel(year: 2024, expanded: true), "Replier 2024")
        XCTAssertEqual(PeriodText.yearText(1), "0001", "le nom du dossier, quatre chiffres")
    }

    // MARK: - US2 : aucune photo cachée

    func testALibraryWithoutAnyRecognizedYearHasNoTreeAndNothingElseChanges() async throws {
        let library = try TemporaryLibrary(prefix: "culling-period-flat")
        created.append(library)
        for name in ["a.jpg", "b.jpg", "Vacances 2024/c.jpg", "2024-05/d.jpg"] { try library.addImage(name, format: .jpeg, width: 16, height: 12) }
        let (model, _) = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == 4 && model.libraryRun.activeRun == nil }
        await settled(model)
        XCTAssertFalse(model.hasPeriodTree, "aucune année reconnue : aucun arbre")
        XCTAssertEqual(model.periodTree.index.outsideCount, 4)
        XCTAssertEqual(model.displayedPhotoCount, 4)
        XCTAssertNil(model.viewScope.activePeriod)
    }

    func testALibraryChosenAtTheLevelOfAYearIsEntirelyOutsideTheStructure() async throws {
        let library = try TemporaryLibrary(prefix: "culling-period-year-level")
        created.append(library)
        // Le dossier choisi est « 2024 » : ses premiers niveaux sont les mois, pas des années.
        for name in ["01/a.jpg", "02/b.jpg", "03/Export/c.jpg", "d.jpg"] { try library.addImage(name, format: .jpeg, width: 16, height: 12) }
        let (model, _) = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == 4 && model.libraryRun.activeRun == nil }
        await settled(model)
        XCTAssertFalse(model.hasPeriodTree)
        XCTAssertEqual(model.periodTree.index.outsideCount, 4, "tout est « hors structure » : il faut choisir le dossier parent qui contient les années")
    }

    func testAnUnreadablePhotoIsCountedInItsPeriod() async throws {
        let library = try TemporaryLibrary(prefix: "culling-period-unreadable")
        created.append(library)
        try library.addImage("2024/05/ok.jpg", format: .jpeg, width: 16, height: 12)
        try library.addFile("2024/05/casse.jpg", contents: "pas une image")
        let (model, _) = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == 2 && model.libraryRun.activeRun == nil }
        await settled(model)
        XCTAssertEqual(model.periodTree.index.count(of: .month(year: 2024, month: 5)), 2, "une photo illisible compte comme les autres")
        model.selectPeriod(.month(year: 2024, month: 5))
        XCTAssertEqual(model.displayedPhotoCount, 2)
    }
}
