import AppKit
import Combine
import CullingCore
@testable import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 007, T002 : **tests de caractérisation** du choix de la vue de la grille, écrits **avant** la mise en commun
/// de la logique de vue (`contracts/vue-exclusive.md`) et verts sur le code qui existait alors.
///
/// Ils décrivent ce que font aujourd'hui les quatre vues existantes (filtre par mot-clé, collection intelligente,
/// collection manuelle, personne) : chaque transition « A → B », chaque sortie, l'échec d'une préparation, un
/// changement de bibliothèque, une actualisation, et ce qui se passe quand l'observation d'une vue quittée se
/// déclenche après coup (invariants I1 à I7). **Aucune assertion n'a le droit d'être modifiée pour accompagner le
/// refactor** : si l'une échoue après lui, c'est le refactor qui a changé un comportement, pas le test qui est faux.
///
/// Modèle réel, vrai indexeur, bibliothèque de 11 photos (`ScopeLibraryFixtures`), dossiers, catalogue et préférences
/// temporaires. Aucune touche système.
@MainActor
final class ScopeTransitionTests: XCTestCase {
    enum Scope: CaseIterable, CustomStringConvertible {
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

    /// Ce que le modèle laisse voir d'une vue, hors sélection.
    struct ViewState: Equatable {
        var filterKey: String?
        var activeCollectionID: Int64?
        var smartCollectionID: Int64?
        var manualCollectionID: Int64?
        var personKey: String?
        var barKind: String?
        var shown: [String]
        var shownCount: Int
        var libraryCount: Int
        var canSave: Bool
        var partial: Bool
    }

    /// Un modèle prêt, sur sa propre bibliothèque et son propre catalogue.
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

    private func enter(_ scope: Scope, _ rig: Rig) {
        switch scope {
        case .filter: rig.model.applyKeywordFilter(pathKey: archKey, components: [ScopeLibraryFixtures.keyword])
        case .smart: rig.model.selectCollection(id: rig.smartID)
        case .manual: rig.model.selectManualCollection(id: rig.manualID)
        case .person: rig.model.selectPerson(nameKey: camilleKey, displayName: ScopeLibraryFixtures.camille)
        }
    }

    private func expected(_ scope: Scope) -> [String] {
        switch scope {
        case .filter, .smart: return ScopeLibraryFixtures.architecturePaths
        case .manual: return ScopeLibraryFixtures.manualOrdered
        case .person: return ScopeLibraryFixtures.paths(of: ScopeLibraryFixtures.camille)
        }
    }

    /// Les sorties **documentées** de chaque vue (contrat `vue-exclusive.md`, section 1).
    private func exits(_ scope: Scope) -> [(name: String, run: (AppModel) -> Void)] {
        switch scope {
        case .filter: return [("clearKeywordFilter", { $0.clearKeywordFilter() })]
        case .smart, .manual: return [("clearKeywordFilter", { $0.clearKeywordFilter() }), ("leaveCollection", { $0.leaveCollection() })]
        case .person: return [("leavePerson", { $0.leavePerson() }), ("leaveCollection", { $0.leaveCollection() })]
        }
    }

    /// Quelle barre la fenêtre montrerait : même priorité que `KeywordFilterBar` (collection intelligente, collection
    /// manuelle, personne, filtre). Copie volontaire : si la fenêtre change d'ordre, ce test doit le dire.
    private func barKind(_ model: AppModel) -> String? {
        if model.activeCollection != nil { return "collection" }
        if model.activeManualCollection != nil { return "manuelle" }
        if model.viewScope.activePerson != nil { return "personne" }
        if model.viewScope.keywordFilter != nil { return "filtre" }
        return nil
    }

    private func state(_ model: AppModel) -> ViewState {
        ViewState(
            filterKey: model.viewScope.keywordFilter?.pathKey, activeCollectionID: model.viewScope.activeCollectionID,
            smartCollectionID: model.activeCollection?.id, manualCollectionID: model.activeManualCollection?.id,
            personKey: model.viewScope.activePerson?.nameKey, barKind: barKind(model),
            shown: model.displayedPhotos.map(\.relativePath), shownCount: model.displayedPhotoCount,
            libraryCount: model.libraryPhotoCount, canSave: model.canSaveCollection, partial: model.isFilterResultPartial
        )
    }

    private func libraryState() -> ViewState {
        ViewState(
            filterKey: nil, activeCollectionID: nil, smartCollectionID: nil, manualCollectionID: nil, personKey: nil, barKind: nil,
            shown: ScopeLibraryFixtures.allPaths, shownCount: ScopeLibraryFixtures.photoCount,
            libraryCount: ScopeLibraryFixtures.photoCount, canSave: false, partial: false
        )
    }

    /// L'état d'une vue, pris en y entrant **depuis la bibliothèque entière**.
    private func freshState(_ scope: Scope, _ rig: Rig) -> ViewState {
        rig.model.clearKeywordFilter()
        enter(scope, rig)
        let result = state(rig.model)
        rig.model.clearKeywordFilter()
        return result
    }

    // MARK: - Entrer dans une vue

    func testEachViewShowsExactlyItsPhotosAndOnlyItsOwnStateIsSet() async throws {
        let rig = try await makeRig()
        XCTAssertEqual(state(rig.model), libraryState(), "départ : la bibliothèque entière, aucune vue")
        for scope in Scope.allCases {
            enter(scope, rig)
            let current = state(rig.model)
            XCTAssertEqual(current.shown, expected(scope), "\(scope) : exactement ses photos, dans l'ordre de la bibliothèque")
            XCTAssertEqual(current.shownCount, expected(scope).count, "\(scope) : le nombre de la grille")
            XCTAssertEqual(current.libraryCount, ScopeLibraryFixtures.photoCount, "\(scope) : N reste celui de la bibliothèque")
            switch scope {
            case .filter:
                XCTAssertEqual(current.filterKey, archKey)
                XCTAssertNil(current.activeCollectionID)
                XCTAssertEqual(current.barKind, "filtre")
                XCTAssertTrue(current.canSave, "un filtre ordinaire peut être enregistré")
            case .smart:
                XCTAssertEqual(current.filterKey, archKey, "une collection intelligente applique son filtre")
                XCTAssertEqual(current.smartCollectionID, rig.smartID)
                XCTAssertEqual(current.barKind, "collection")
                XCTAssertFalse(current.canSave)
            case .manual:
                XCTAssertNil(current.filterKey)
                XCTAssertEqual(current.manualCollectionID, rig.manualID)
                XCTAssertEqual(current.activeCollectionID, rig.manualID)
                XCTAssertEqual(current.barKind, "manuelle")
            case .person:
                XCTAssertNil(current.filterKey)
                XCTAssertNil(current.activeCollectionID)
                XCTAssertEqual(current.personKey, camilleKey)
                XCTAssertEqual(current.barKind, "personne")
            }
            rig.model.clearKeywordFilter()
        }
    }

    // MARK: - Les transitions A → B (I1, I2)

    func testEveryTransitionLeavesOnlyTheLastViewActiveAndRecomputesTheGridOnce() async throws {
        let rig = try await makeRig()
        for b in Scope.allCases {
            let fresh = freshState(b, rig)
            for a in Scope.allCases {
                enter(a, rig)
                XCTAssertEqual(rig.model.displayedPhotos.map(\.relativePath), expected(a), "\(a) affichée avant \(a) → \(b)")
                var emitted: [[String]] = []
                cancellables.append(rig.model.$displayedPhotos.dropFirst().sink { emitted.append($0.map(\.relativePath)) })
                let token = rig.model.gridFocusToken
                enter(b, rig)
                cancellables = []
                XCTAssertEqual(state(rig.model), fresh, "\(a) → \(b) : même état qu'en y entrant depuis la bibliothèque entière, rien de \(a) ne reste")
                XCTAssertEqual(emitted, [expected(b)], "\(a) → \(b) : une seule grille publiée, jamais une grille intermédiaire")
                XCTAssertGreaterThan(rig.model.gridFocusToken, token, "\(a) → \(b) : le clavier revient à la grille")
                rig.model.clearKeywordFilter()
                XCTAssertEqual(state(rig.model), libraryState(), "\(a) → \(b) → sortie : la bibliothèque entière")
            }
        }
    }

    func testTheSelectionIsKeptIfItsPhotoIsInTheNewViewAndClearedOtherwiseNeverMoved() async throws {
        let rig = try await makeRig()
        let model = rig.model
        for a in Scope.allCases {
            for b in Scope.allCases {
                let both = expected(a).filter(expected(b).contains)
                let onlyA = expected(a).filter { !expected(b).contains($0) }
                if let path = both.first {
                    enter(a, rig)
                    model.selectedPhotoID = try photoID(path, in: model)
                    enter(b, rig)
                    XCTAssertEqual(model.selectedPhotoID, try photoID(path, in: model), "\(a) → \(b) : la sélection est dans \(b), elle est conservée")
                    model.clearKeywordFilter()
                }
                if let path = onlyA.first {
                    enter(a, rig)
                    model.selectedPhotoID = try photoID(path, in: model)
                    enter(b, rig)
                    XCTAssertNil(model.selectedPhotoID, "\(a) → \(b) : la sélection n'est pas dans \(b), elle est vidée, pas déplacée")
                    model.clearKeywordFilter()
                }
                model.selectedPhotoID = nil
            }
        }
    }

    // MARK: - Les sorties

    func testEveryDocumentedExitReturnsTheWholeLibraryKeepsTheSelectionAndGivesTheKeyboardBack() async throws {
        let rig = try await makeRig()
        let model = rig.model
        for scope in Scope.allCases {
            for exit in exits(scope) {
                enter(scope, rig)
                model.selectedPhotoID = try photoID(expected(scope)[0], in: model)
                var emitted: [[String]] = []
                cancellables.append(model.$displayedPhotos.dropFirst().sink { emitted.append($0.map(\.relativePath)) })
                let token = model.gridFocusToken
                exit.run(model)
                cancellables = []
                XCTAssertEqual(state(model), libraryState(), "\(scope), \(exit.name) : la bibliothèque entière, plus aucune vue")
                XCTAssertEqual(emitted, [ScopeLibraryFixtures.allPaths], "\(scope), \(exit.name) : une seule grille publiée")
                XCTAssertEqual(model.selectedPhotoID, try photoID(expected(scope)[0], in: model), "\(scope), \(exit.name) : la sélection est conservée")
                XCTAssertGreaterThan(model.gridFocusToken, token, "\(scope), \(exit.name) : le clavier revient à la grille")
                model.selectedPhotoID = nil
            }
        }
    }

    func testExitsThatDoNotApplyDoNothingAndLeaveTheKeyboardAlone() async throws {
        let rig = try await makeRig()
        let model = rig.model
        // Rien d'actif : aucune sortie ne change quoi que ce soit.
        let token = model.gridFocusToken
        model.clearKeywordFilter()
        model.leaveCollection()
        model.leavePerson()
        XCTAssertEqual(state(model), libraryState())
        XCTAssertEqual(model.gridFocusToken, token, "rien à quitter : le clavier n'est pas redemandé")

        // Un simple filtre n'est pas une collection : « quitter la collection » et « quitter la personne » n'y touchent pas.
        enter(.filter, rig)
        let filtered = state(model)
        let filterToken = model.gridFocusToken
        model.leaveCollection()
        model.leavePerson()
        XCTAssertEqual(state(model), filtered, "le filtre ordinaire n'est pas touché par la sortie d'une collection ni d'une personne")
        XCTAssertEqual(model.gridFocusToken, filterToken)
        model.clearKeywordFilter()

        // « Quitter la personne » ne touche ni une collection manuelle ni une collection intelligente.
        for scope in [Scope.manual, .smart] {
            enter(scope, rig)
            let before = state(model)
            model.leavePerson()
            XCTAssertEqual(state(model), before, "\(scope) : leavePerson() est sans effet")
            model.clearKeywordFilter()
        }
        // « Retirer le filtre » quitte aussi la personne (la barre d'une personne n'a pas d'autre sortie que la sienne,
        // mais la sortie générale de la grille la ramène à la bibliothèque).
        enter(.person, rig)
        model.clearKeywordFilter()
        XCTAssertEqual(state(model), libraryState())
    }

    // MARK: - Échec d'une préparation (I4)

    func testAnEntryWhoseQueryFailsChangesNothingAndSaysSoWithoutALeftoverView() async throws {
        let breakers: [(Scope, String)] = [
            (.filter, "src_tag"), (.smart, "src_tag"), (.manual, "cull_member"), (.person, "src_person"),
        ]
        for (b, table) in breakers {
            let rig = try await makeRig()
            let model = rig.model
            // La vue déjà affichée : une autre que b, avec une photo sélectionnée.
            let a: Scope = b == .manual ? .person : .manual
            enter(a, rig)
            model.selectedPhotoID = try photoID(expected(a)[0], in: model)
            let before = state(model)
            let selection = model.selectedPhotoID
            let token = model.gridFocusToken
            try TestCatalog.rawExecute("ALTER TABLE \(table) RENAME TO \(table)_off", at: rig.catalogFile)
            enter(b, rig)
            try TestCatalog.rawExecute("ALTER TABLE \(table)_off RENAME TO \(table)", at: rig.catalogFile)
            XCTAssertNotNil(model.keywordError, "\(b) : l'échec est signalé")
            XCTAssertEqual(state(model), before, "\(b) : la vue précédente reste, aucune vue à moitié appliquée")
            XCTAssertEqual(model.selectedPhotoID, selection, "\(b) : la sélection ne change pas")
            XCTAssertEqual(model.gridFocusToken, token, "\(b) : le clavier n'est pas redemandé")
        }
    }

    // MARK: - Observation d'une vue quittée (I7)

    func testTheObservationOfAViewThatWasLeftChangesNothingAfterwards() async throws {
        let pairs: [(from: Scope, to: Scope)] = [
            (.filter, .person), (.filter, .manual), (.smart, .person), (.smart, .manual),
            (.person, .filter), (.person, .manual), (.manual, .filter), (.manual, .person),
        ]
        for (a, b) in pairs {
            let rig = try await makeRig()
            let model = rig.model
            enter(a, rig)
            enter(b, rig)
            let before = state(model)
            let extra: String
            switch a {
            case .filter, .smart:
                // Un autre outil ajoute le mot-clé à une photo qui n'en avait pas.
                try ScopeLibraryFixtures.rewrite(rig.library, architecture: true, people: [])
                extra = ScopeLibraryFixtures.rewrittenPath
            case .person:
                try ScopeLibraryFixtures.rewrite(rig.library, architecture: false, people: [ScopeLibraryFixtures.camille])
                extra = ScopeLibraryFixtures.rewrittenPath
            case .manual:
                extra = "2023/07/b1.jpg"
            }
            if a == .manual {
                // La collection quittée reçoit une photo : sa propre observation ne doit pas réagir.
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
            XCTAssertEqual(state(model), before, "\(a) → \(b) : un changement des données de \(a) après sa sortie ne touche pas la vue \(b)")

            // La preuve que le changement a bien eu lieu : en revenant à \(a), il y est.
            model.clearKeywordFilter()
            enter(a, rig)
            XCTAssertTrue(model.displayedPhotos.map(\.relativePath).contains(extra), "\(a) : le changement a bien été pris en compte (l'essai est efficace)")
        }
    }

    // MARK: - Actualisation (la vue reste)

    func testARefreshKeepsTheViewThatIsDisplayed() async throws {
        let rig = try await makeRig()
        let model = rig.model
        for scope in Scope.allCases {
            enter(scope, rig)
            let before = state(model)
            model.selectedPhotoID = try photoID(expected(scope)[0], in: model)
            model.refresh()
            await waitUntil { model.libraryRun.activeRun == nil }
            await settled(model)
            XCTAssertEqual(state(model), before, "\(scope) : l'actualisation ne change ni la vue ni la grille")
            XCTAssertEqual(model.selectedPhotoID, try photoID(expected(scope)[0], in: model), "\(scope) : la sélection reste")
            model.selectedPhotoID = nil
            model.clearKeywordFilter()
        }
    }

    // MARK: - Changement de bibliothèque (I5)

    func testSwitchingLibraryClearsEveryViewAndNothingIsRestoredOnReturn() async throws {
        let rig = try await makeRig()
        let model = rig.model
        let other = try TemporaryLibrary(prefix: "culling-scope-other")
        created.append(other)
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.2), to: "z1.jpg", in: other)
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.3), to: "z2.jpg", in: other)
        let firstID = try XCTUnwrap(model.selectedLibraryID)
        await model.add(folder: other.root)
        await waitUntil { model.photos.count == 2 && model.libraryRun.activeRun == nil }
        await settled(model)
        let otherID = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertNotEqual(otherID, firstID)

        for scope in Scope.allCases {
            model.select(libraryID: firstID)
            await waitUntil { model.photos.count == ScopeLibraryFixtures.photoCount && model.libraryRun.activeRun == nil }
            await settled(model)
            await waitUntil { model.collectionLists.collections.count == 1 && model.collectionLists.manualCollections.count == 1 && model.peopleList.people.count == 2 }
            enter(scope, rig)
            XCTAssertEqual(model.displayedPhotos.map(\.relativePath), expected(scope), "\(scope) : affichée")
            model.selectedPhotoID = try photoID(expected(scope)[0], in: model)

            model.select(libraryID: otherID)
            XCTAssertNil(model.viewScope.keywordFilter, "\(scope) : aucune vue ne suit dans l'autre bibliothèque")
            XCTAssertNil(model.viewScope.activeCollectionID)
            XCTAssertNil(model.activeCollection)
            XCTAssertNil(model.activeManualCollection)
            XCTAssertNil(model.viewScope.activePerson)
            XCTAssertNil(model.selectedPhotoID)
            XCTAssertFalse(model.canSaveCollection)
            await waitUntil { model.photos.count == 2 && model.libraryRun.activeRun == nil }
            await settled(model)
            XCTAssertEqual(model.displayedPhotos.map(\.relativePath), ["z1.jpg", "z2.jpg"], "\(scope) : l'autre bibliothèque est entière")

            model.select(libraryID: firstID)
            await waitUntil { model.photos.count == ScopeLibraryFixtures.photoCount && model.libraryRun.activeRun == nil }
            await settled(model)
            XCTAssertEqual(state(model), libraryState(), "\(scope) : au retour, la vue n'est pas restaurée")
        }
    }
}
