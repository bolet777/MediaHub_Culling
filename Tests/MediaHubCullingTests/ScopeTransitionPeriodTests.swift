import AppKit
import Combine
import CullingCore
@testable import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 007, T021 : la **période** comme cinquième vue. Les huit transitions « période ↔ {filtre, collection
/// intelligente, collection manuelle, personne} », les sorties, l'échec d'une préparation, l'observation d'une vue
/// quittée, et l'intégrité des données après une série de navigations (I1 à I8 du contrat `vue-exclusive.md`).
///
/// **Fichier à part, à dessein** : `ScopeTransitionTests` (caractérisation, écrit avant le refactor) reste
/// **identique octet pour octet** ; ce fichier-ci l'étend avec la période sans toucher une seule de ses assertions.
/// Même bibliothèque (`ScopeLibraryFixtures`, 11 photos), même montage, modèle réel, vrai indexeur, tout est
/// temporaire. Aucune touche système.
@MainActor
final class ScopeTransitionPeriodTests: XCTestCase {
    enum Other: CaseIterable, CustomStringConvertible {
        case filter, smart, manual, person
        var description: String {
            switch self {
            case .filter: return "filtre"
            case .smart: return "collection intelligente"
            case .manual: return "collection manuelle"
            case .person: return "personne"
            }
        }
    }

    /// Mars 2024 de la bibliothèque : `2024/03/a3`, `b2`, `c1` et `Export/c2` (quatre photos, dont une du mot-clé,
    /// deux de Thomas, une de Camille, une de la collection manuelle).
    let march = PeriodSelection.month(year: 2024, month: 3)
    let marchPaths = PeriodLibraryFixtures.libraryOrder(["2024/03/a3.jpg", "2024/03/b2.jpg", "2024/03/c1.jpg", "2024/03/Export/c2.jpg"])

    /// Ce que le modèle laisse voir d'une vue, hors sélection.
    struct ViewState: Equatable {
        var filterKey: String?
        var activeCollectionID: Int64?
        var smartCollectionID: Int64?
        var manualCollectionID: Int64?
        var personKey: String?
        var period: PeriodSelection?
        var barKind: String?
        var shown: [String]
        var shownCount: Int
        var libraryCount: Int
        var canSave: Bool
    }

    struct Rig {
        let model: AppModel
        let library: TemporaryLibrary
        let smartID: Int64
        let manualID: Int64
        let catalogFile: URL
    }

    private var created: [TemporaryLibrary] = []
    private var supports: [URL] = []
    private var models: [AppModel] = []
    private var preferenceNames: [String] = []
    private var cancellables: [AnyCancellable] = []

    private let archKey = KeywordNormalization.key(of: [ScopeLibraryFixtures.keyword])
    private let camilleKey = KeywordNormalization.comparisonForm(ScopeLibraryFixtures.camille)
    private let thomasKey = KeywordNormalization.comparisonForm(ScopeLibraryFixtures.thomas)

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

    /// Modèle prêt : 11 photos lues, une collection intelligente (« Archi »), une collection manuelle (« Choix »).
    private func makeRig() async throws -> Rig {
        let library = try TemporaryLibrary(prefix: "culling-scope-transition")
        created.append(library)
        try ScopeLibraryFixtures.populate(library)
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-scope-model-\(UUID().uuidString)")
        supports.append(support)
        let preferences = "culling-test-scope-\(UUID().uuidString)"
        preferenceNames.append(preferences)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferences)!,
            keywordIndexer: { KeywordIndexer(catalog: $0) }, chooseFolder: { nil }
        )
        models.append(model)
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == ScopeLibraryFixtures.photoCount && model.libraryRun.activeRun == nil }
        await settled(model)
        await waitUntil { model.peopleList.people.count == 2 }
        XCTAssertEqual(model.photos.count, ScopeLibraryFixtures.photoCount)

        // Collection intelligente : le filtre « Architecture », enregistré puis quitté.
        model.applyKeywordFilter(pathKey: archKey, components: [ScopeLibraryFixtures.keyword])
        model.beginSavingCollection()
        model.setCollectionDraftName("Archi")
        model.submitCollectionDraft()
        let smartID = try XCTUnwrap(model.viewScope.activeCollectionID, "la collection est devenue la vue active")
        model.clearKeywordFilter()

        // Collection manuelle : trois photos choisies, qui ne coïncident avec aucune autre vue.
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Choix")
        model.submitCollectionDraft()
        let manualID = try XCTUnwrap(model.collectionLists.manualCollections.first { $0.collection.name == "Choix" }?.id)
        for path in ScopeLibraryFixtures.manualPaths {
            model.selectedPhotoID = try photoID(path, in: model)
            model.addSelectedPhoto(toCollection: manualID)
        }
        model.selectedPhotoID = nil
        XCTAssertEqual(model.collectionLists.manualCollections.first?.presentCount, 3)
        return Rig(
            model: model, library: library, smartID: smartID, manualID: manualID,
            catalogFile: support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
        )
    }

    private func photoID(_ path: String, in model: AppModel) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    private func enter(_ scope: Other, _ rig: Rig) {
        switch scope {
        case .filter: rig.model.applyKeywordFilter(pathKey: archKey, components: [ScopeLibraryFixtures.keyword])
        case .smart: rig.model.selectCollection(id: rig.smartID)
        case .manual: rig.model.selectManualCollection(id: rig.manualID)
        case .person: rig.model.selectPerson(nameKey: camilleKey, displayName: ScopeLibraryFixtures.camille)
        }
    }

    private func expected(_ scope: Other) -> [String] {
        switch scope {
        case .filter, .smart: return ScopeLibraryFixtures.architecturePaths
        case .manual: return ScopeLibraryFixtures.manualOrdered
        case .person: return ScopeLibraryFixtures.paths(of: ScopeLibraryFixtures.camille)
        }
    }

    /// Quelle barre la fenêtre montrerait : même priorité que `KeywordFilterBar`. Copie volontaire.
    private func barKind(_ model: AppModel) -> String? {
        if model.activeCollection != nil { return "collection" }
        if model.activeManualCollection != nil { return "manuelle" }
        if model.viewScope.activePerson != nil { return "personne" }
        if model.viewScope.activePeriod != nil { return "période" }
        if model.viewScope.keywordFilter != nil { return "filtre" }
        return nil
    }

    private func state(_ model: AppModel) -> ViewState {
        ViewState(
            filterKey: model.viewScope.keywordFilter?.pathKey, activeCollectionID: model.viewScope.activeCollectionID,
            smartCollectionID: model.activeCollection?.id, manualCollectionID: model.activeManualCollection?.id,
            personKey: model.viewScope.activePerson?.nameKey, period: model.viewScope.activePeriod, barKind: barKind(model),
            shown: model.displayedPhotos.map(\.relativePath), shownCount: model.displayedPhotoCount,
            libraryCount: model.libraryPhotoCount, canSave: model.canSaveCollection
        )
    }

    private func libraryState() -> ViewState {
        ViewState(
            filterKey: nil, activeCollectionID: nil, smartCollectionID: nil, manualCollectionID: nil, personKey: nil, period: nil,
            barKind: nil, shown: ScopeLibraryFixtures.allPaths, shownCount: ScopeLibraryFixtures.photoCount,
            libraryCount: ScopeLibraryFixtures.photoCount, canSave: false
        )
    }

    private func freshState(_ scope: Other, _ rig: Rig) -> ViewState {
        rig.model.clearKeywordFilter()
        enter(scope, rig)
        let result = state(rig.model)
        rig.model.clearKeywordFilter()
        return result
    }

    private func freshPeriodState(_ rig: Rig, _ selection: PeriodSelection) -> ViewState {
        rig.model.clearKeywordFilter()
        rig.model.selectPeriod(selection)
        let result = state(rig.model)
        rig.model.leavePeriod()
        return result
    }

    private func dumpCatalog(_ rig: Rig) throws -> [String: [[String]]] {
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

    // MARK: - Les huit transitions (I1, I2)

    func testAPeriodShowsExactlyItsPhotosAndNothingOfAnotherView() async throws {
        let rig = try await makeRig()
        XCTAssertEqual(state(rig.model), libraryState())
        rig.model.selectPeriod(march)
        let current = state(rig.model)
        XCTAssertEqual(current.shown, marchPaths)
        XCTAssertEqual(current.period, march)
        XCTAssertEqual(current.barKind, "période")
        XCTAssertNil(current.filterKey)
        XCTAssertNil(current.activeCollectionID)
        XCTAssertNil(current.personKey)
        XCTAssertFalse(current.canSave, "une période ne s'enregistre pas comme collection")
        XCTAssertEqual(current.libraryCount, ScopeLibraryFixtures.photoCount)
    }

    func testEveryTransitionBetweenAPeriodAndAnotherViewLeavesOnlyTheLastViewActive() async throws {
        let rig = try await makeRig()
        let model = rig.model
        let freshMarch = freshPeriodState(rig, march)
        for other in Other.allCases {
            let freshOther = freshState(other, rig)

            // autre → période
            enter(other, rig)
            XCTAssertEqual(model.displayedPhotos.map(\.relativePath), expected(other))
            var emitted: [[String]] = []
            cancellables.append(model.$displayedPhotos.dropFirst().sink { emitted.append($0.map(\.relativePath)) })
            var token = model.gridFocusToken
            model.selectPeriod(march)
            cancellables = []
            XCTAssertEqual(state(model), freshMarch, "\(other) → période : même état qu'en y entrant depuis la bibliothèque entière, rien de \(other) ne reste")
            XCTAssertEqual(emitted, [marchPaths], "\(other) → période : une seule grille publiée")
            XCTAssertGreaterThan(model.gridFocusToken, token, "\(other) → période : le clavier revient à la grille")
            model.leavePeriod()
            XCTAssertEqual(state(model), libraryState(), "\(other) → période → sortie : la bibliothèque entière")

            // période → autre
            model.selectPeriod(march)
            emitted = []
            cancellables.append(model.$displayedPhotos.dropFirst().sink { emitted.append($0.map(\.relativePath)) })
            token = model.gridFocusToken
            enter(other, rig)
            cancellables = []
            XCTAssertEqual(state(model), freshOther, "période → \(other) : même état qu'en y entrant depuis la bibliothèque entière, rien de la période ne reste")
            XCTAssertNil(model.viewScope.activePeriod)
            XCTAssertEqual(emitted, [expected(other)], "période → \(other) : une seule grille publiée")
            XCTAssertGreaterThan(model.gridFocusToken, token, "période → \(other) : le clavier revient à la grille")
            model.clearKeywordFilter()
            XCTAssertEqual(state(model), libraryState(), "période → \(other) → sortie : la bibliothèque entière")
        }
    }

    func testTheSelectionIsKeptIfItsPhotoIsInTheNewViewAndClearedOtherwiseNeverMoved() async throws {
        let rig = try await makeRig()
        let model = rig.model
        for other in Other.allCases {
            let both = expected(other).filter(marchPaths.contains)
            let onlyOther = expected(other).filter { !marchPaths.contains($0) }
            let onlyMarch = marchPaths.filter { !expected(other).contains($0) }
            if let path = both.first {
                enter(other, rig)
                model.selectedPhotoID = try photoID(path, in: model)
                model.selectPeriod(march)
                XCTAssertEqual(model.selectedPhotoID, try photoID(path, in: model), "\(other) → période : la photo est dans mars, conservée")
                model.selectedPhotoID = try photoID(path, in: model)
                enter(other, rig)
                XCTAssertEqual(model.selectedPhotoID, try photoID(path, in: model), "période → \(other) : la photo est dans \(other), conservée")
                model.clearKeywordFilter()
            }
            if let path = onlyOther.first {
                enter(other, rig)
                model.selectedPhotoID = try photoID(path, in: model)
                model.selectPeriod(march)
                XCTAssertNil(model.selectedPhotoID, "\(other) → période : la photo n'est pas dans mars, vidée, pas déplacée")
                model.leavePeriod()
            }
            if let path = onlyMarch.first {
                model.selectPeriod(march)
                model.selectedPhotoID = try photoID(path, in: model)
                enter(other, rig)
                XCTAssertNil(model.selectedPhotoID, "période → \(other) : la photo de mars n'est pas dans \(other), vidée, pas déplacée")
                model.clearKeywordFilter()
            }
            model.selectedPhotoID = nil
        }
    }

    // MARK: - Les sorties

    func testEveryExitOfAPeriodReturnsTheWholeLibraryKeepsTheSelectionAndGivesTheKeyboardBack() async throws {
        let rig = try await makeRig()
        let model = rig.model
        let exits: [(String, (AppModel) -> Void)] = [
            ("leavePeriod", { $0.leavePeriod() }), ("leaveCollection", { $0.leaveCollection() }),
            ("clearKeywordFilter", { $0.clearKeywordFilter() }),
        ]
        for exit in exits {
            model.selectPeriod(march)
            model.selectedPhotoID = try photoID(marchPaths[0], in: model)
            var emitted: [[String]] = []
            cancellables.append(model.$displayedPhotos.dropFirst().sink { emitted.append($0.map(\.relativePath)) })
            let token = model.gridFocusToken
            exit.1(model)
            cancellables = []
            XCTAssertEqual(state(model), libraryState(), "\(exit.0) : la bibliothèque entière, plus aucune vue")
            XCTAssertEqual(emitted, [ScopeLibraryFixtures.allPaths], "\(exit.0) : une seule grille publiée")
            XCTAssertEqual(model.selectedPhotoID, try photoID(marchPaths[0], in: model), "\(exit.0) : la sélection est conservée")
            XCTAssertGreaterThan(model.gridFocusToken, token, "\(exit.0) : le clavier revient à la grille")
            model.selectedPhotoID = nil
        }
        // `leavePerson` ne touche pas une période ; les autres sorties « qui ne s'appliquent pas » ne bougent rien.
        model.selectPeriod(march)
        let before = state(model)
        model.leavePerson()
        XCTAssertEqual(state(model), before, "leavePerson() est sans effet sur une période")
        model.leavePeriod()
        let token = model.gridFocusToken
        model.leavePeriod()
        XCTAssertEqual(model.gridFocusToken, token, "rien à quitter : le clavier n'est pas redemandé")
    }

    // MARK: - Échec d'une préparation (I4)

    func testAnEntryWhoseQueryFailsLeavesThePeriodExactlyAsItWas() async throws {
        let breakers: [(Other, String)] = [(.filter, "src_tag"), (.smart, "src_tag"), (.manual, "cull_member"), (.person, "src_person")]
        for (other, table) in breakers {
            let rig = try await makeRig()
            let model = rig.model
            model.selectPeriod(march)
            model.selectedPhotoID = try photoID(marchPaths[0], in: model)
            let before = state(model)
            let token = model.gridFocusToken
            try TestCatalog.rawExecute("ALTER TABLE \(table) RENAME TO \(table)_off", at: rig.catalogFile)
            enter(other, rig)
            try TestCatalog.rawExecute("ALTER TABLE \(table)_off RENAME TO \(table)", at: rig.catalogFile)
            XCTAssertNotNil(model.keywordError, "\(other) : l'échec est signalé")
            XCTAssertEqual(state(model), before, "\(other) : la période reste, aucune vue à moitié appliquée")
            XCTAssertEqual(model.selectedPhotoID, try photoID(marchPaths[0], in: model))
            XCTAssertEqual(model.gridFocusToken, token, "\(other) : le clavier n'est pas redemandé")
        }
    }

    func testChoosingAPeriodNeverFailsForWantOfAQueryBecauseThereIsNone() async throws {
        let rig = try await makeRig()
        // Toutes les tables de lecture sont indisponibles : une période ne les lit pas (I8).
        for table in ["src_tag", "src_person", "cull_member", "cull_collection"] {
            try TestCatalog.rawExecute("ALTER TABLE \(table) RENAME TO \(table)_off", at: rig.catalogFile)
        }
        rig.model.selectPeriod(march)
        let during = state(rig.model)
        for table in ["src_tag", "src_person", "cull_member", "cull_collection"] {
            try TestCatalog.rawExecute("ALTER TABLE \(table)_off RENAME TO \(table)", at: rig.catalogFile)
        }
        XCTAssertEqual(during.shown, marchPaths, "la période s'affiche sans lire ces tables")
        XCTAssertNil(rig.model.keywordError)
    }

    // MARK: - Observation d'une vue quittée (I7)

    func testTheObservationOfAViewThatWasLeftForAPeriodChangesNothingAfterwards() async throws {
        for other in Other.allCases {
            let rig = try await makeRig()
            let model = rig.model
            enter(other, rig)
            model.selectPeriod(march)
            let before = state(model)
            let extra: String
            switch other {
            case .filter, .smart:
                try ScopeLibraryFixtures.rewrite(rig.library, architecture: true, people: [])
                extra = ScopeLibraryFixtures.rewrittenPath
            case .person:
                try ScopeLibraryFixtures.rewrite(rig.library, architecture: false, people: [ScopeLibraryFixtures.camille])
                extra = ScopeLibraryFixtures.rewrittenPath
            case .manual:
                extra = "2023/07/b1.jpg"
            }
            if other == .manual {
                model.selectedPhotoID = try photoID(extra, in: model)
                model.addSelectedPhoto(toCollection: rig.manualID)
                model.selectedPhotoID = nil
                try await Task.sleep(nanoseconds: 100_000_000)
            } else {
                model.refresh()
                await waitUntil { model.libraryRun.activeRun == nil }
                await settled(model)
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            XCTAssertEqual(state(model), before, "\(other) → période : un changement des données de \(other) après sa sortie ne touche pas la période")

            model.leavePeriod()
            enter(other, rig)
            XCTAssertTrue(model.displayedPhotos.map(\.relativePath).contains(extra), "\(other) : le changement a bien eu lieu (l'essai est efficace)")
        }
    }

    // MARK: - Rien n'est modifié par la navigation (I8, SC-007)

    func testALongSeriesOfNavigationsLeavesDecisionsMembershipsKeywordsAndPeopleIdentical() async throws {
        let rig = try await makeRig()
        let model = rig.model
        let before = try dumpCatalog(rig)
        let folderBefore = try rig.library.snapshot()
        XCTAssertFalse(before.isEmpty)
        for round in 0 ..< 2 {
            for other in Other.allCases {
                model.selectPeriod(march)
                enter(other, rig)
                model.selectPeriod(.year(2024))
                model.selectPeriod(.outside)
                enter(other, rig)
                model.selectPeriod(.month(year: 2023, month: 7))
                model.clearKeywordFilter()
            }
            model.selectPeriod(.yearWithoutMonth(2024))
            model.leaveCollection()
            XCTAssertEqual(state(model), libraryState(), "tour \(round)")
        }
        XCTAssertEqual(try dumpCatalog(rig), before, "décisions, collections, appartenances, mots-clés et personnes : aucune table n'a changé")
        XCTAssertEqual(try rig.library.snapshot(), folderBefore, "le dossier de photos est identique")
    }

    func testADecisionTakenInAPeriodIsTheDecisionOfThePhotoInEveryOtherView() async throws {
        let rig = try await makeRig()
        let model = rig.model
        model.selectPeriod(march)
        let target = try photoID("2024/03/c1.jpg", in: model)   // aussi dans la collection manuelle
        model.selectedPhotoID = target
        model.decide(.keep)
        await waitUntil { model.decisionState.decisions[target] == .keep }
        XCTAssertEqual(model.decisionState.decisions[target], .keep)
        model.selectManualCollection(id: rig.manualID)
        XCTAssertEqual(model.decisionState.decisions[target], .keep, "dans la collection manuelle : la même décision")
        model.selectPeriod(.year(2024))
        XCTAssertEqual(model.decisionState.decisions[target], .keep, "dans l'année : la même décision")
        model.leavePeriod()
        XCTAssertEqual(model.decisionState.decisions, [target: .keep], "et c'est la seule décision")
    }

    func testAMembershipChangedInAPeriodIsTheMembershipOfThePhotoEverywhere() async throws {
        let rig = try await makeRig()
        let model = rig.model
        model.selectPeriod(march)
        let target = try photoID("2024/03/a3.jpg", in: model)
        model.selectedPhotoID = target
        model.addSelectedPhoto(toCollection: rig.manualID)
        XCTAssertEqual(model.collectionLists.manualCollections.first { $0.id == rig.manualID }?.presentCount, 4)
        XCTAssertEqual(model.viewScope.activePeriod, march, "ajouter à une collection ne change pas la vue")
        model.selectManualCollection(id: rig.manualID)
        XCTAssertTrue(model.displayedPhotos.map(\.relativePath).contains("2024/03/a3.jpg"))
        XCTAssertEqual(model.displayedPhotoCount, 4)
    }
}
