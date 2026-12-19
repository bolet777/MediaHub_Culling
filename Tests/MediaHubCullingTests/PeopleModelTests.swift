import AppKit
import CullingCore
@testable import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Personnes vues du modèle réel (slice 006) : section, vue d'une personne, bloc de la photo, portée
/// exclusive, actualisation, relancement. Les 29 photos de `PeopleLibraryFixtures` sont lues par le vrai
/// indexeur ; dossiers, catalogue et préférences sont temporaires. Aucune touche système.
///
/// Ces fixtures prouvent ce qu'elles contiennent. Elles ne prouvent rien sur les fichiers réels de digiKam
/// ou d'un autre outil.
@MainActor
final class PeopleModelTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var second: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""
    private var fixtures: [PeopleFixture] = []

    private var catalogFile: URL { support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName) }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-people-model-\(UUID().uuidString)")
        preferencesName = "culling-test-people-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-people-model")
        second = try TemporaryLibrary(prefix: "culling-people-model-other")
        fixtures = try PeopleLibraryFixtures.populate(library)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Autre"]), shade: 0.3), to: "z1.jpg", in: second)
        try PeopleLibraryFixtures.populateMany(second, people: 2, longNames: false)
    }

    override func tearDown() async throws {
        models.forEach { $0.shutDown() }
        models = []
        library.remove()
        second.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Aides

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    /// Compte les ouvertures de fichiers demandées au lecteur.
    private final class SpyReader: KeywordMetadataReading, @unchecked Sendable {
        private let inner = MetadataReader()
        private let lock = NSLock()
        private var calls: [String] = []
        var all: [String] { lock.lock(); defer { lock.unlock() }; return calls }
        private func record(_ kind: String, _ url: URL) { lock.lock(); calls.append("\(kind):\(url.lastPathComponent)"); lock.unlock() }
        func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult { inner.readImage(at: url, fileExtension: fileExtension) }
        func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
            record("image", url)
            return inner.readImageWithPeople(at: url, fileExtension: fileExtension)
        }
    }

    private actor Gate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func open() {
            isOpen = true
            waiters.forEach { $0.resume() }
            waiters = []
        }
    }

    /// Indexeur qui ne lit rien et attend qu'on le libère : la lecture reste « en cours ».
    private struct GatedIndexer: KeywordIndexing {
        let gate: Gate
        func run(
            library: Bibliotheque, root: URL, retryUnreadable: Bool,
            progress: @Sendable (Int, Int) -> Void
        ) async -> KeywordIndexOutcome {
            progress(0, 29)
            await gate.wait()
            return .completed(read: 0, failedPhotos: 0)
        }
    }

    private func makeModel(
        folders: FolderAccessing = OpenFolderAccess(), indexer: (@Sendable (Catalog) -> any KeywordIndexing)? = nil
    ) -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: folders, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: indexer ?? { KeywordIndexer(catalog: $0) }, chooseFolder: { nil }
        )
        models.append(model)
        return model
    }

    private func readyModel() async -> AppModel {
        let model = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == PeopleLibraryFixtures.photoCount && model.libraryRun.activeRun == nil }
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
        await waitUntil { model.peopleList.people.count == PeopleLibraryFixtures.expectedPeople.count }
        XCTAssertEqual(model.photos.count, PeopleLibraryFixtures.photoCount)
        return model
    }

    private func select(_ path: String, in model: AppModel) throws {
        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    private func personKey(_ name: String, in model: AppModel) throws -> String {
        try XCTUnwrap(model.peopleList.people.first { $0.displayName == name }, name).nameKey
    }

    private func open(_ name: String, in model: AppModel) throws {
        let person = try XCTUnwrap(model.peopleList.people.first { $0.displayName == name }, name)
        model.selectPerson(nameKey: person.nameKey, displayName: person.displayName)
    }

    private func shown(_ model: AppModel) -> [String] { model.displayedPhotos.map(\.relativePath) }

    private func rows(_ table: String) throws -> [[String]] {
        try TestCatalog.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2", at: catalogFile)
    }

    private static let untouched = ["cull_decision", "cull_collection", "cull_member", "src_asset", "src_root"]

    private func dump(_ tables: [String] = untouched) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try rows(table) }
        return result
    }

    private func path(_ id: String) -> String { fixtures.first { $0.id == id }!.path }

    // MARK: - Section

    func testTheSectionListsTheFivePeopleWithTheFrozenCounts() async {
        let model = await readyModel()
        XCTAssertEqual(model.peopleList.people.map { "\($0.displayName) \($0.photoCount)" }, PeopleLibraryFixtures.expectedPeople.map { "\($0.name) \($0.count)" })
        XCTAssertEqual(model.peopleList.rows(keeping: model.viewScope.activePerson).count, 5)
        XCTAssertEqual(model.peopleList.visibleRows(keeping: model.viewScope.activePerson).count, 5, "moins de huit : tout est montré, sans dépliant")
        XCTAssertEqual(PeopleText.count(8, provisional: false), "8")
        XCTAssertEqual(PeopleText.count(8, provisional: true), "8…")
        XCTAssertEqual(PeopleText.rowLabel(model.peopleList.people[1], provisional: false), "Personne Camille, 7 photos")
        XCTAssertEqual(PeopleText.rowLabel(model.peopleList.people[1], provisional: true), "Personne Camille, nombre provisoire")
    }

    func testLimitsOfTheLibraryAreCountedAndTheirLinesSaySoWithoutConcludingNoPerson() async {
        let model = await readyModel()
        await waitUntil { model.peopleList.readLimits == PeopleReadLimits(photosUnread: 3, photosPotentiallyIncomplete: 4) }
        XCTAssertEqual(model.peopleList.readLimits, PeopleReadLimits(photosUnread: 3, photosPotentiallyIncomplete: 4))
        XCTAssertEqual(PeopleText.unreadLine(3), "3 photos : personnes non lues.")
        XCTAssertEqual(PeopleText.unreadLine(1), "1 photo : personnes non lues.")
        XCTAssertEqual(PeopleText.incompleteLine(4), "Lecture des noms de personnes potentiellement incomplète (4 photos).")
        XCTAssertEqual(PeopleText.incompleteLine(1), "Lecture des noms de personnes potentiellement incomplète (1 photo).")
        XCTAssertEqual(PeopleText.incompleteCompact(4), "Lecture incomplète · 4 photos")
        XCTAssertEqual(PeopleText.incompleteCompact(1), "Lecture incomplète · 1 photo")
        XCTAssertTrue(PeopleText.incompleteAccessibility(4).contains(PeopleText.incompleteLine(4)))
        XCTAssertTrue(PeopleText.incompleteAccessibility(4).contains(PeopleText.incompleteCompact(4)))
        XCTAssertNotEqual(PeopleText.incompleteCompact(4), PeopleText.incompleteLine(4))
        XCTAssertNil(PeopleText.emptyLine(
            provisional: false, limits: PeopleReadLimits(photosUnread: 3, photosPotentiallyIncomplete: 4)
        ), "des photos non lues ou incomplètes : on ne dit pas qu'aucune personne a été trouvée")
    }

    func testEmptyStatesAreHonest() async throws {
        // Une bibliothèque lue sans aucun nom : « Aucune personne trouvée ».
        let empty = try TemporaryLibrary(prefix: "culling-people-empty")
        defer { empty.remove() }
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.4), to: "a.jpg", in: empty)
        let model = makeModel()
        await model.start()?.value
        await model.add(folder: empty.root)
        await waitUntil { model.photos.count == 1 && model.libraryRun.activeRun == nil }
        XCTAssertTrue(model.peopleList.people.isEmpty)
        XCTAssertFalse(model.arePeopleCountsProvisional)
        XCTAssertEqual(PeopleText.none, "Aucune personne trouvée")
        XCTAssertEqual(PeopleText.emptyLine(provisional: false, limits: .none), PeopleText.none)
        XCTAssertEqual(model.peopleList.readLimits, .none)

        // Pendant la lecture : « Lecture des fichiers… » et nombres provisoires, jamais « aucune personne ».
        let gate = Gate()
        let reading = makeModel(indexer: { _ in GatedIndexer(gate: gate) })
        await reading.start()?.value
        await reading.add(folder: library.root)
        await waitUntil { reading.photos.count == PeopleLibraryFixtures.photoCount && reading.libraryRun.keywordIndexing != .idle }
        XCTAssertTrue(reading.arePeopleCountsProvisional)
        XCTAssertTrue(reading.peopleList.people.isEmpty)
        XCTAssertEqual(PeopleText.reading, "Lecture des fichiers…")
        XCTAssertEqual(PeopleText.emptyLine(provisional: true, limits: .none), PeopleText.reading)
        XCTAssertFalse(PeopleText.reading.localizedCaseInsensitiveContains("aucune personne"))
        await gate.open()
    }

    func testAPersonViewOpenedWhileReadingIsPartialUntilTheReadingEnds() async throws {
        let gate = Gate()
        let model = makeModel(indexer: { _ in GatedIndexer(gate: gate) })
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == PeopleLibraryFixtures.photoCount && model.libraryRun.keywordIndexing != .idle }
        XCTAssertFalse(model.isFilterResultPartial, "aucune portée : rien n'est partiel")
        model.selectPerson(nameKey: KeywordNormalization.comparisonForm("Camille"), displayName: "Camille")
        XCTAssertNotNil(model.viewScope.activePerson)
        XCTAssertTrue(model.isFilterResultPartial, "la vue d'une personne pendant la lecture est partielle (signalée dans la barre)")
        await gate.open()
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
        XCTAssertFalse(model.isFilterResultPartial, "la lecture est finie : le résultat n'est plus partiel")
    }

    func testTheListIsNeverTruncatedSilentlyEightRowsThenAllWithTheirTotal() async throws {
        let many = try TemporaryLibrary(prefix: "culling-people-many")
        defer { many.remove() }
        try PeopleLibraryFixtures.populateMany(many, people: 41, longNames: false)
        let model = makeModel()
        await model.start()?.value
        await model.add(folder: many.root)
        await waitUntil { model.photos.count == 42 && model.libraryRun.activeRun == nil }
        await waitUntil { model.peopleList.people.count == 41 }
        XCTAssertEqual(model.peopleList.people.count, 41)
        XCTAssertEqual(model.peopleList.visibleRows(keeping: model.viewScope.activePerson).count, 8)
        XCTAssertEqual(PeopleText.allPeople(41), "Toutes les personnes (41)")
        XCTAssertEqual(model.peopleList.rows(keeping: model.viewScope.activePerson).count, 41, "le total annoncé est celui de la liste complète")

        let token = model.gridFocusToken
        model.togglePeopleList()
        XCTAssertEqual(model.peopleList.visibleRows(keeping: model.viewScope.activePerson).count, 41, "déplié sur place")
        XCTAssertGreaterThan(model.gridFocusToken, token, "le dépliant rend le clavier à la grille")
        model.togglePeopleList()
        XCTAssertEqual(model.peopleList.visibleRows(keeping: model.viewScope.activePerson).count, 8)
        XCTAssertEqual(PeopleText.lessPeople, "Moins de personnes")
    }

    // MARK: - Vue d'une personne

    func testOpeningAPersonShowsExactlyItsPhotosAndTheThreeCountersAgree() async throws {
        let model = await readyModel()
        let token = model.gridFocusToken
        try open("Camille", in: model)
        let camille = try XCTUnwrap(model.peopleList.people.first { $0.displayName == "Camille" })
        XCTAssertEqual(model.displayedPhotoCount, 7)
        XCTAssertEqual(model.displayedPhotoCount, camille.photoCount, "grille == ligne")
        let catalog = try Catalog(directory: support.appendingPathComponent("catalog"))
        let ids = try catalog.photoIDs(inLibrary: try XCTUnwrap(model.selectedLibraryID), withPerson: camille.nameKey)
        XCTAssertEqual(model.displayedPhotos.map(\.id), ids, "même requête, même ordre que la bibliothèque")
        XCTAssertEqual(
            Set(shown(model)),
            Set(["P01", "P02", "P06", "P08", "P12", "P24", "P28"].map(path)),
            "les sept photos de « Camille », « camille » comprises"
        )
        XCTAssertEqual(shown(model), shown(model).sorted { $0.lowercased() < $1.lowercased() }, "ordre de la grille")
        XCTAssertEqual(
            PeopleText.bar(name: "Camille", shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: false),
            "Personne : Camille · 7 photos sur 29"
        )
        XCTAssertEqual(
            PeopleText.bar(name: "Camille", shown: 7, total: 29, partial: true),
            "Personne : Camille · 7 photos sur 29 · résultat partiel, lecture en cours"
        )
        XCTAssertEqual(model.viewScope.activePerson?.nameKey, camille.nameKey)
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier reste à la grille")
        XCTAssertNil(model.viewScope.keywordFilter)
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertNil(model.viewScope.memberPhotoIDs)
        XCTAssertFalse(model.canSaveCollection, "une personne n'est pas un filtre enregistrable")
    }

    func testAPersonWhoseNameIsSpelledSeveralWaysIsOneLineAndTheLongerNameAnotherOne() async throws {
        let model = await readyModel()
        XCTAssertEqual(model.peopleList.people.filter { $0.nameKey.hasPrefix("camille") }.map(\.displayName).sorted(), ["Camille", "Camille Durand"])
        XCTAssertEqual(model.peopleList.people.filter { $0.displayName.lowercased().hasPrefix("camille") && !$0.displayName.contains(" ") }.count, 1)
        try open("Éloïse", in: model)
        XCTAssertEqual(model.displayedPhotoCount, 1, "« Éloïse » : IPTC (le `.xmp` du GIF n'est pas lu) ; « Eloise » sans accent ne s'y mêle pas")
        XCTAssertEqual(Set(shown(model)), Set([path("P05")]))
    }

    func testTheSelectionIsKeptWhenItsPhotoIsInTheViewAndClearedOtherwiseThenKeptOnLeaving() async throws {
        let model = await readyModel()
        try select(path("P01"), in: model)
        let kept = try XCTUnwrap(model.selectedPhotoID)
        try open("Camille", in: model)
        XCTAssertEqual(model.selectedPhotoID, kept, "sa photo est dans la vue")

        model.leavePerson()
        XCTAssertEqual(model.displayedPhotoCount, 29)
        XCTAssertEqual(model.selectedPhotoID, kept, "quitter conserve la sélection")

        try select(path("P21"), in: model)
        try open("Camille", in: model)
        XCTAssertNil(model.selectedPhotoID, "sa photo n'est pas dans la vue : sélection vidée, sans en choisir une autre")
    }

    func testEveryWayOutOfAPersonGivesBackTheWholeLibrary() async throws {
        let model = await readyModel()
        for leave in [
            { model.leavePerson() }, { model.leaveCollection() }, { model.clearKeywordFilter() },
        ] as [() -> Void] {
            try open("Thomas", in: model)
            XCTAssertEqual(model.displayedPhotoCount, 8)
            leave()
            XCTAssertNil(model.viewScope.activePerson)
            XCTAssertEqual(model.displayedPhotoCount, 29, "toute la bibliothèque, pas seulement un filtre retiré")
        }
        model.leavePerson()
        XCTAssertEqual(model.displayedPhotoCount, 29, "sans personne ouverte : sans effet")
    }

    // MARK: - Portée exclusive

    func testOnlyOneScopeExistsAtAnyTimeAcrossEveryTransition() async throws {
        let model = await readyModel()
        func scopes() -> [String] {
            var found: [String] = []
            if model.viewScope.keywordFilter != nil { found.append("filtre") }
            if model.viewScope.memberPhotoIDs != nil { found.append("manuelle") }
            if model.viewScope.activePerson != nil { found.append("personne") }
            return found
        }
        // Une collection manuelle de deux photos et une collection intelligente.
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("À imprimer")
        model.submitCollectionDraft()
        let manual = try XCTUnwrap(model.collectionLists.manualCollections.first).id
        for index in [0, 3] {
            model.selectedPhotoID = model.photos[index].id
            model.addSelectedPhoto(toCollection: manual)
        }
        model.applyKeywordFilter(pathKey: KeywordNormalization.key(of: ["Camille"]), components: ["Camille"])
        XCTAssertEqual(model.displayedPhotoCount, 1, "le mot-clé « Camille » de P09")
        model.beginSavingCollection()
        model.setCollectionDraftName("Camille mot-clé")
        model.submitCollectionDraft()
        let smart = try XCTUnwrap(model.collectionLists.collections.first).id
        model.leaveCollection()
        XCTAssertEqual(scopes(), [])

        try open("Camille", in: model)
        XCTAssertEqual(scopes(), ["personne"])

        model.applyKeywordFilter(pathKey: KeywordNormalization.key(of: ["Camille"]), components: ["Camille"])
        XCTAssertEqual(scopes(), ["filtre"], "un filtre remplace la personne")
        XCTAssertNil(model.viewScope.activePerson)
        XCTAssertEqual(model.displayedPhotoCount, 1)

        try open("Sophie", in: model)
        XCTAssertEqual(scopes(), ["personne"], "une personne remplace le filtre")
        XCTAssertNil(model.viewScope.keywordFilter)
        XCTAssertEqual(model.displayedPhotoCount, 5)

        model.selectManualCollection(id: manual)
        XCTAssertEqual(scopes(), ["manuelle"], "une collection manuelle remplace la personne")
        XCTAssertNil(model.viewScope.activePerson)
        XCTAssertEqual(model.displayedPhotoCount, 2)

        try open("Thomas", in: model)
        XCTAssertEqual(scopes(), ["personne"], "une personne remplace la collection manuelle")
        XCTAssertNil(model.viewScope.memberPhotoIDs)
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertNil(model.activeManualCollection)
        XCTAssertEqual(model.displayedPhotoCount, 8)

        model.selectCollection(id: smart)
        XCTAssertEqual(scopes(), ["filtre"], "une collection intelligente remplace la personne")
        XCTAssertNil(model.viewScope.activePerson)
        XCTAssertEqual(model.viewScope.activeCollectionID, smart)

        try open("Thomas", in: model)
        XCTAssertEqual(scopes(), ["personne"], "une personne remplace la collection intelligente")
        XCTAssertNil(model.viewScope.activeCollectionID, "plus aucune collection active")
        XCTAssertNil(model.activeCollection)

        try open("Sophie", in: model)
        XCTAssertEqual(model.viewScope.activePerson?.displayName, "Sophie", "une personne remplace une autre")
        XCTAssertEqual(model.displayedPhotoCount, 5)

        model.openKeywordList()
        try open("Thomas", in: model)
        XCTAssertFalse(model.keywordList.isOpen, "la liste des mots-clés se ferme")
    }

    func testChangingLibraryDropsThePersonAndShowsThePeopleOfTheOtherLibraryOnly() async throws {
        let model = await readyModel()
        let first = try XCTUnwrap(model.selectedLibraryID)
        try open("Camille", in: model)
        model.togglePeopleList()

        await model.add(folder: second.root)
        await waitUntil { model.photos.count == 4 && model.libraryRun.activeRun == nil }
        await waitUntil { model.peopleList.people.count == 2 }
        XCTAssertNil(model.viewScope.activePerson, "une personne ne vaut que pour sa bibliothèque")
        XCTAssertEqual(model.peopleList.people.map(\.displayName).sorted(), ["Personne 00", "Personne 01"])
        XCTAssertFalse(model.peopleList.isExpanded)
        XCTAssertEqual(model.displayedPhotoCount, 4)

        model.select(libraryID: first)
        await waitUntil { model.photos.count == PeopleLibraryFixtures.photoCount && model.peopleList.people.count == 5 }
        XCTAssertNil(model.viewScope.activePerson, "jamais conservée au retour")
        XCTAssertEqual(model.displayedPhotoCount, 29)
        XCTAssertTrue(model.peopleList.people.contains { $0.displayName == "Camille" })
    }

    // MARK: - Bloc de la photo

    func testThePanelStatesForEveryFixtureNeverSayNoPersonAfterAFailedOrLimitedRead() async throws {
        let model = await readyModel()
        for fixture in fixtures {
            try select(fixture.path, in: model)
            await waitUntil { model.selectedPeopleInfo.state != .pending }
            let info = model.selectedPeopleInfo
            XCTAssertEqual(info.state, fixture.state, "\(fixture.id)")
            XCTAssertEqual(info.summary, fixture.people.sorted { $0.lowercased() < $1.lowercased() }, "\(fixture.id)")
            let text = PeopleText.status(info, indexing: .idle)
            switch fixture.state {
            case .withPeople: XCTAssertEqual(text, "", fixture.id)
            case .unread: XCTAssertEqual(text, "Personnes non lues", fixture.id)
            case .noPerson:
                let limited = fixture.notices.contains { PeopleText.isLimit($0) }
                XCTAssertEqual(text, limited ? "Aucune personne lue" : "Aucune personne inscrite", fixture.id)
            case .pending: XCTFail(fixture.id)
            }
            XCTAssertEqual(info.notices.filter(PeopleText.isLimit).map(PeopleText.notice).allSatisfy {
                $0.hasPrefix("Lecture des noms de personnes potentiellement incomplète")
            }, true, fixture.id)
            if !fixture.notices.isEmpty || fixture.state == .unread {
                XCTAssertNotEqual(text, "Aucune personne inscrite", "\(fixture.id) : une lecture ratée ou limitée n'est jamais « aucune personne inscrite »")
            }
            if fixture.unnamedFaces > 0 { XCTAssertEqual(info.unnamedFaces, fixture.unnamedFaces, fixture.id) }
        }
    }

    func testAKeywordNamedLikeAPersonIsNoPersonButTheKeywordIsIntact() async throws {
        let model = await readyModel()
        try select(path("P09"), in: model)
        await waitUntil { model.selectedPeopleInfo.state != .pending && model.selectedKeywordInfo.state != .pending }
        XCTAssertEqual(PeopleText.status(model.selectedPeopleInfo, indexing: .idle), "Aucune personne inscrite")
        XCTAssertEqual(model.selectedKeywordInfo.keywords.map(\.displayText).sorted(), ["Camille", "People/Thomas"])
    }

    func testUnnamedFacesAndInvalidZonesAreGreyLinesNotPeople() async throws {
        let model = await readyModel()
        try select(path("P10"), in: model)
        await waitUntil { model.selectedPeopleInfo.state != .pending }
        XCTAssertEqual(model.selectedPeopleInfo.unnamedFaces, 1)
        XCTAssertEqual(PeopleText.unnamedFaces(1), "1 visage sans nom")
        XCTAssertEqual(PeopleText.unnamedFaces(2), "2 visages sans nom")
        XCTAssertTrue(model.selectedPeopleInfo.people.isEmpty)
        try select(path("P16"), in: model)
        await waitUntil { model.selectedPeopleInfo.invalidRegions == 1 }
        XCTAssertEqual(PeopleText.invalidRegions(1), "1 zone de géométrie invalide")
        XCTAssertEqual(model.selectedPeopleInfo.summary, ["Sophie [image · zone de visage]"], "le nom est conservé")
    }

    func testThePanelNeverShowsThePeopleOfAPreviousSelectionAndAClickOnANameOpensItsView() async throws {
        let model = await readyModel()
        try select(path("P08"), in: model)
        await waitUntil { model.selectedPeopleInfo.people.count == 2 }
        XCTAssertEqual(model.selectedPeopleInfo.summary, ["Camille [image · zone de visage]", "Thomas [image · zone de visage]"])
        XCTAssertEqual(PeopleText.panelRowLabel(model.selectedPeopleInfo.people[0]), "Personne Camille, provenance image, zone de visage")
        XCTAssertEqual(PeopleText.schemasText(model.selectedPeopleInfo.people[0]), "MWG")

        model.selectedPhotoID = nil
        XCTAssertEqual(model.selectedPeopleInfo, .pending)
        try select(path("P21"), in: model)
        XCTAssertTrue(model.selectedPeopleInfo.people.isEmpty, "aucune personne d'une sélection précédente")

        try select(path("P08"), in: model)
        await waitUntil { model.selectedPeopleInfo.people.count == 2 }
        let token = model.gridFocusToken
        let thomas = try XCTUnwrap(model.selectedPeopleInfo.people.first { $0.displayName == "Thomas" })
        model.selectPerson(nameKey: thomas.nameKey, displayName: thomas.displayName)
        XCTAssertEqual(model.viewScope.activePerson?.displayName, "Thomas")
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertEqual(model.selectedPhotoID, model.photos.first { $0.relativePath == path("P08") }?.id, "sa photo est dans la vue")
        XCTAssertGreaterThan(model.gridFocusToken, token)
    }

    func testThePanelSaysNotYetReadWhileTheReadingIsPending() async throws {
        let gate = Gate()
        let model = makeModel(indexer: { _ in GatedIndexer(gate: gate) })
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == PeopleLibraryFixtures.photoCount && model.libraryRun.keywordIndexing != .idle }
        try select(path("P01"), in: model)
        XCTAssertEqual(model.selectedPeopleInfo, .pending)
        XCTAssertEqual(PeopleText.status(model.selectedPeopleInfo, indexing: model.libraryRun.keywordIndexing), "Lecture des personnes en cours…")
        XCTAssertEqual(PeopleText.status(.pending, indexing: .idle, discovering: .running(found: 3)), "Lecture des personnes à venir…")
        XCTAssertEqual(PeopleText.status(.pending, indexing: .idle), "Personnes pas encore lues")
        await gate.open()
    }

    // MARK: - Parole prudente

    func testNoTextOfThePeopleInterfaceClaimsRecognitionOrIdentity() async throws {
        let model = await readyModel()
        var texts: [String] = [
            PeopleText.sectionTitle, PeopleText.sectionHelp, PeopleText.reading, PeopleText.none, PeopleText.leave,
            PeopleText.lessPeople, PeopleText.noPhoto, PeopleText.incomplete, PeopleText.allPeople(12),
            PeopleText.unreadLine(2), PeopleText.incompleteLine(2), PeopleText.incompleteCompact(2),
            PeopleText.incompleteAccessibility(2), PeopleText.panelTitle,
            PeopleText.unnamedFaces(1), PeopleText.invalidRegions(2), PeopleText.leftAnnouncement(total: 29),
            PeopleText.bar(name: "Camille", shown: 7, total: 29, partial: true),
            PeopleText.barAccessibility(name: "Camille", shown: 7, total: 29, partial: false),
            PeopleText.announcement(name: "Camille", shown: 7, total: 29),
        ]
        texts += model.peopleList.people.map { PeopleText.rowLabel($0, provisional: false) }
        texts += model.peopleList.people.map { PeopleText.rowLabel($0, provisional: true) }
        for fixture in fixtures {
            try select(fixture.path, in: model)
            await waitUntil { model.selectedPeopleInfo.state != .pending }
            let info = model.selectedPeopleInfo
            texts.append(PeopleText.status(info, indexing: .idle))
            texts += info.notices.map(PeopleText.notice)
            texts += info.people.map(PeopleText.panelRowLabel)
            texts += info.people.map(PeopleText.schemasText)
        }
        for text in texts {
            let lower = text.lowercased()
            for forbidden in ["reconnu", "reconnai", "identifi", "même personne", "visage reconnu", "mêmes personnes"] {
                XCTAssertFalse(lower.contains(forbidden), "« \(text) » contient « \(forbidden) »")
            }
        }
        XCTAssertTrue(PeopleText.sectionHelp.contains("Noms inscrits dans les fichiers"))
        XCTAssertTrue(PeopleText.sectionHelp.contains("GIF et WebP : les noms ne sont pas lus"))
        XCTAssertTrue(PeopleText.barAccessibility(name: "Camille", shown: 1, total: 2, partial: false).contains("nom inscrit dans les fichiers"))
        XCTAssertEqual(PeopleText.incomplete, "Lecture des noms de personnes potentiellement incomplète")
    }

    // MARK: - Actualisation

    func testRefreshFollowsTheFilesAndAPersonWithNoPhotoLeftStaysOpenAtZeroUntilLeft() async throws {
        let model = await readyModel()
        try open("Camille Durand", in: model)
        XCTAssertEqual(model.displayedPhotoCount, 1)
        try select(path("P13"), in: model)

        // Le nom disparaît du fichier (image réécrite sans personne).
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.9), to: path("P13"), in: library)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: library.url(path("P13")).path)
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.displayedPhotos.isEmpty }
        await waitUntil { !model.peopleList.people.contains { $0.displayName == "Camille Durand" } }

        XCTAssertEqual(model.viewScope.activePerson?.displayName, "Camille Durand", "la vue ne se ferme jamais seule")
        XCTAssertTrue(model.displayedPhotos.isEmpty)
        XCTAssertNil(model.selectedPhotoID, "la photo est sortie de la vue sans geste : sélection vidée")
        let row = try XCTUnwrap(model.peopleList.rows(keeping: model.viewScope.activePerson).first { $0.nameKey == model.viewScope.activePerson?.nameKey }, "la ligne reste")
        XCTAssertEqual(row.photoCount, 0)
        XCTAssertEqual(PeopleText.noPhoto, "Aucune photo de la bibliothèque ne porte plus ce nom.")

        model.leavePerson()
        XCTAssertEqual(model.displayedPhotoCount, 29)
        XCTAssertFalse(model.peopleList.rows(keeping: model.viewScope.activePerson).contains { $0.displayName == "Camille Durand" }, "elle disparaît de la liste après la sortie")
        XCTAssertEqual(model.peopleList.people.map(\.displayName), ["Thomas", "Camille", "Sophie", "Éloïse"])
    }

    func testRefreshAddingANameToAnImageUpdatesTheCountsAndTheOpenViewAndRereadsEveryPhoto() async throws {
        let model = await readyModel()
        try open("Sophie", in: model)
        XCTAssertEqual(model.displayedPhotoCount, 5)

        // Un `.xmp` qui nomme « Sophie » ne change rien (074) ; l'image réécrite avec ce nom, si.
        let packet = PeopleXMP.packet([PeopleXMP.mwg([PeopleRegion(name: "Sophie", x: 0.5, y: 0.5, w: 0.2, h: 0.3)])])
        try KeywordFixtures.write(packet, to: "sans-metadonnees.jpg.xmp", in: library)
        guard case let .written(named) = try PeopleImages.image(.jpeg, packet: packet) else { return XCTFail("image") }
        try KeywordFixtures.write(named, to: "sans-metadonnees.jpg", in: library, modified: Date().addingTimeInterval(60))
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.displayedPhotoCount == 6 }

        XCTAssertEqual(model.displayedPhotoCount, 6, "la vue ouverte suit")
        XCTAssertEqual(model.peopleList.people.first { $0.displayName == "Sophie" }?.photoCount, 6, "la ligne suit")
        XCTAssertEqual(model.viewScope.activePerson?.displayName, "Sophie")
        // Slice 084 (Q4) : « Actualiser » relit toutes les photos (avant : la photo modifiée et l'image illisible).
        XCTAssertEqual(model.libraryRun.refreshReport?.reread, model.photos.count, "toutes les photos relues")
    }

    func testDecisionsAreWrittenFromAPersonViewLikeAnywhereAndReadingNeverTouchesThem() async throws {
        let model = await readyModel()
        try open("Thomas", in: model)
        model.setAdvanceAfterDecision(true)
        let ids = model.displayedPhotos.map(\.id)
        model.selectedPhotoID = ids[0]
        model.decide(.keep)
        await waitUntil { model.decisionState.decisions[ids[0]] == .keep }
        XCTAssertEqual(model.selectedPhotoID, ids[1], "l'avance suit la grille de la personne")
        XCTAssertEqual(model.displayedPhotoCount, 8, "décider ne retire pas la photo de la vue")
        let before = try dump()
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil }
        await waitUntil { model.libraryRun.keywordIndexing == .idle }
        XCTAssertEqual(try dump(), before, "décisions, collections et photos octet pour octet")
        XCTAssertEqual(model.decisionState.decisions, [ids[0]: .keep])
    }

    // MARK: - Mise à jour d'un catalogue de la 005

    func testAnUpdatedCatalogRereadsEachPhotoOnceThenNothingAndTouchesNoDecisionOrCollection() async throws {
        // Un catalogue « de la 005 » : lu, avec décisions et collections, mais sans lecture des personnes.
        let first = await readyModel()
        first.beginCreatingManualCollection(addingSelectedPhoto: false)
        first.setCollectionDraftName("À imprimer")
        first.submitCollectionDraft()
        try select(path("P01"), in: first)
        first.addSelectedPhoto(toCollection: try XCTUnwrap(first.collectionLists.manualCollections.first).id)
        first.decide(.keep)
        await waitUntil { first.decisionState.decisions.count == 1 }
        first.shutDown()
        models.removeAll()
        let before = try dump()
        // Slice 075 : rejouer v6 recréerait l'ancienne forme de `src_person` (avec `container`), que v22 a retirée.
        // Un catalogue de la 005 se reconnaît à ses photos sans lecture des personnes : on retire ces lignes.
        try TestCatalog.rawExecute("""
            DELETE FROM src_person; DELETE FROM src_person_read;
            """, at: catalogFile)

        // Première ouverture : chaque photo est relue UNE fois (mots-clés et personnes par une ouverture).
        let spy = SpyReader()
        let updated = makeModel(indexer: { KeywordIndexer(catalog: $0, reader: spy) })
        await updated.start()?.value
        await waitUntil { updated.photos.count == PeopleLibraryFixtures.photoCount && updated.libraryRun.activeRun == nil }
        await waitUntil { updated.peopleList.people.count == 5 }
        let images = spy.all.filter { $0.hasPrefix("image:") }
        XCTAssertEqual(images.count, PeopleLibraryFixtures.photoCount, "chaque photo relue une fois")
        XCTAssertEqual(Set(images).count, images.count, "aucune ouverture en double")
        XCTAssertEqual(updated.peopleList.people.map { "\($0.displayName) \($0.photoCount)" }, PeopleLibraryFixtures.expectedPeople.map { "\($0.name) \($0.count)" })
        XCTAssertEqual(try dump(), before, "décisions, collections, photos : octet pour octet")
        updated.shutDown()
        models.removeAll()

        // Seconde ouverture : aucune relecture.
        let spyAgain = SpyReader()
        let relaunched = makeModel(indexer: { KeywordIndexer(catalog: $0, reader: spyAgain) })
        await relaunched.start()?.value
        await waitUntil { relaunched.photos.count == PeopleLibraryFixtures.photoCount && relaunched.libraryRun.activeRun == nil }
        await waitUntil { relaunched.peopleList.people.count == 5 }
        XCTAssertEqual(spyAgain.all, [], "rien n'est relu au relancement")
        XCTAssertEqual(relaunched.peopleList.people.count, 5, "la section revient du catalogue")
        XCTAssertNil(relaunched.viewScope.activePerson, "la vue n'est pas restaurée")
        XCTAssertEqual(try dump(), before)
    }

    // MARK: - Échec du catalogue

    func testACatalogFailureOpeningAPersonShowsANonModalMessageAndLeavesTheGridAsItWas() async throws {
        let model = await readyModel()
        let reference = shown(model)
        try TestCatalog.rawExecute("DROP TABLE src_person", at: catalogFile)
        model.selectPerson(nameKey: "camille", displayName: "Camille")
        XCTAssertNil(model.viewScope.activePerson, "pas de vue à moitié appliquée")
        XCTAssertEqual(shown(model), reference, "la grille est inchangée")
        let message = try XCTUnwrap(model.keywordError)
        XCTAssertTrue(message.hasPrefix("La personne n'a pas pu être affichée"))
        XCTAssertNil(model.notice, "ni alerte ni feuille")
    }
}
