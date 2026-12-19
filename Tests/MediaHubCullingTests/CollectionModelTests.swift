import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Collections intelligentes vues du modèle réel (slice 004) : création depuis le filtre,
/// affichage, persistance, suivi des fichiers, nombres provisoires, règle non reconnue,
/// renommage, suppression, échec du catalogue. Les 29 photos de `KeywordFixtures.populate`
/// sont lues par le vrai indexeur ; dossiers, catalogue et préférences sont temporaires.
/// Aucune touche système.
@MainActor
final class CollectionModelTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var second: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""
    private var cancellables: [AnyCancellable] = []

    private let lieuxArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Lieux", "Architecture"]), components: ["Lieux", "Architecture"]
    )
    private let architecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Architecture"]), components: ["Architecture"]
    )
    private let stylesArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Styles", "Architecture"]), components: ["Styles", "Architecture"]
    )
    private let lieux = KeywordFilter(pathKey: KeywordNormalization.key(of: ["Lieux"]), components: ["Lieux"])

    private var catalogFile: URL { support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName) }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-collection-model-\(UUID().uuidString)")
        preferencesName = "culling-test-collection-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-collection-model")
        second = try TemporaryLibrary(prefix: "culling-collection-model-other")
        try KeywordFixtures.populate(library)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Autre"]), shade: 0.3), to: "z1.jpg", in: second)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(digiKamTagsList: ["Lieux/Architecture"]), shade: 0.6), to: "z2.jpg", in: second)
    }

    override func tearDown() async throws {
        cancellables = []
        models.forEach { $0.shutDown() }
        models = []
        library.remove()
        second.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Indexeurs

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

    /// Compte ce que chaque lecture a relu ; peut rester « en cours » jusqu'à l'ouverture d'une porte.
    private final class Reads: @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [Int] = []
        private var gate: Gate?
        func record(_ read: Int) { lock.lock(); counts.append(read); lock.unlock() }
        var all: [Int] { lock.lock(); defer { lock.unlock() }; return counts }
        func hold(_ gate: Gate?) { lock.lock(); self.gate = gate; lock.unlock() }
        var held: Gate? { lock.lock(); defer { lock.unlock() }; return gate }
    }

    private struct CountingIndexer: KeywordIndexing {
        let catalog: Catalog
        let reads: Reads
        func run(
            library: Bibliotheque, root: URL, retryUnreadable: Bool,
            progress: @Sendable (Int, Int) -> Void
        ) async -> KeywordIndexOutcome {
            if let gate = reads.held {
                progress(7, 29)
                await gate.wait()
            }
            let outcome = await KeywordIndexer(catalog: catalog).run(
                library: library, root: root, retryUnreadable: retryUnreadable, progress: progress
            )
            if case let .completed(read, _, _) = outcome { reads.record(read) }
            return outcome
        }
    }

    // MARK: - Aides

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func makeModel(
        reads: Reads = Reads(), idle: Bool = false, folders: FolderAccessing = OpenFolderAccess()
    ) -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: folders, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: idle ? { _ in IdleKeywordIndexer() } : { CountingIndexer(catalog: $0, reads: reads) },
            chooseFolder: { nil }
        )
        models.append(model)
        return model
    }

    /// Modèle sur la première bibliothèque, toutes ses photos affichées et tous ses mots-clés lus.
    private func readyModel(reads: Reads = Reads()) async -> AppModel {
        let model = makeModel(reads: reads)
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount }
        model.openKeywordList()
        await waitUntil {
            model.keywordList.keywords.first { $0.pathKey == self.lieuxArchitecture.pathKey }?.photoCount == 8
                && model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle && model.libraryRun.activeRun == nil
        }
        model.closeKeywordList()
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount)
        return model
    }

    private func apply(_ filter: KeywordFilter, in model: AppModel) {
        model.applyKeywordFilter(pathKey: filter.pathKey, components: filter.components)
    }

    /// Filtre, ouvre la feuille et crée la collection (nom proposé ou donné).
    @discardableResult
    private func save(_ filter: KeywordFilter, as name: String? = nil, in model: AppModel) -> Int64? {
        apply(filter, in: model)
        model.beginSavingCollection()
        if let name { model.setCollectionDraftName(name) }
        model.submitCollectionDraft()
        return model.viewScope.activeCollectionID
    }

    private func names(_ model: AppModel) -> [String] { model.displayedPhotos.map(\.relativePath) }
    private func nameSet(_ model: AppModel) -> Set<String> { Set(names(model)) }

    private func select(_ name: String, in model: AppModel) throws {
        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == name }, name).id
    }

    private func count(of name: String, in model: AppModel) -> Int? {
        model.collectionLists.collections.first { $0.collection.name == name }?.photoCount
    }

    private func dump(_ tables: [String]) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try TestCatalog.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2", at: catalogFile) }
        return result
    }

    private static let untouchedTables = ["cull_decision", "src_asset", "src_root", "src_meta", "src_keyword", "src_tag"]

    private func expectedLieuxArchitecture() throws -> Set<String> {
        try XCTUnwrap(KeywordFixtures.filterExpectations.first { $0.keyword == ["Lieux", "Architecture"] }).photos
    }

    // MARK: - Enregistrer (story 1)

    func testSavingIsOfferedOnlyWithAnOrdinaryFilterNeverWithoutOneNorInsideACollection() async throws {
        let model = await readyModel()
        XCTAssertFalse(model.canSaveCollection, "aucun filtre : on ne crée jamais une collection sans règle")
        model.beginSavingCollection()
        XCTAssertNil(model.collectionDraft)

        apply(lieuxArchitecture, in: model)
        XCTAssertTrue(model.canSaveCollection)

        save(lieuxArchitecture, in: model)
        XCTAssertNotNil(model.viewScope.activeCollectionID)
        XCTAssertFalse(model.canSaveCollection, "déjà une collection : la commande n'est pas offerte")
        model.beginSavingCollection()
        XCTAssertNil(model.collectionDraft)

        model.leaveCollection()
        XCTAssertFalse(model.canSaveCollection, "plus de filtre")
    }

    func testTheSheetProposesTheLastComponentAndRemindsTheRule() async throws {
        let model = await readyModel()
        apply(lieuxArchitecture, in: model)
        model.beginSavingCollection()
        XCTAssertEqual(model.collectionDraft?.name, "Architecture")
        XCTAssertEqual(model.collectionDraft?.ruleText, "Mot-clé : Lieux › Architecture")
        XCTAssertNil(model.collectionDraft?.message)
        model.setCollectionDraftName("Mes bâtiments")
        XCTAssertEqual(model.collectionDraft?.name, "Mes bâtiments", "le nom proposé est modifiable")
        model.cancelCollectionDraft()

        apply(stylesArchitecture, in: model)
        model.beginSavingCollection()
        XCTAssertEqual(model.collectionDraft?.name, "Architecture", "trois « Architecture » : la ligne de règle les distingue")
        XCTAssertEqual(model.collectionDraft?.ruleText, "Mot-clé : Styles › Architecture")
    }

    func testCreatingFromTheFilterGivesTheRowTheCountTheActiveStateAndTheBar() async throws {
        let model = await readyModel()
        apply(lieuxArchitecture, in: model)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        model.beginSavingCollection()
        model.submitCollectionDraft()   // « Créer » avec le nom proposé : 2 gestes

        XCTAssertNil(model.collectionDraft, "la feuille se ferme")
        let row = try XCTUnwrap(model.collectionLists.collections.first)
        XCTAssertEqual(model.collectionLists.collections.count, 1)
        XCTAssertEqual(row.collection.name, "Architecture")
        XCTAssertEqual(row.collection.kind, .smart)
        XCTAssertEqual(CoreModelL10n.collectionRuleDisplayText(row.collection.rule), "Mot-clé : Lieux › Architecture")
        XCTAssertEqual(row.photoCount, 8)
        XCTAssertEqual(CollectionText.count(row.photoCount, provisional: false), "8")
        XCTAssertEqual(model.viewScope.activeCollectionID, row.id, "la collection est active")
        XCTAssertEqual(model.activeCollection?.collection.name, "Architecture")
        XCTAssertEqual(nameSet(model), try expectedLieuxArchitecture(), "la grille montre le filtre de la règle")
        XCTAssertEqual(
            CollectionText.bar(name: row.collection.name, shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: model.isFilterResultPartial),
            "Collection : Architecture · 8 photos sur 29"
        )
        XCTAssertEqual(CollectionText.rowLabel(row, provisional: false),
                       "Collection intelligente Architecture, règle : mot-clé Lieux › Architecture, 8 photos")
        XCTAssertNil(model.keywordError)
    }

    func testRefusedNamesCreateNothingAndKeepTheSheetOpenWithAMessage() async throws {
        let model = await readyModel()
        apply(lieuxArchitecture, in: model)
        model.beginSavingCollection()

        for (name, message) in [
            ("", CollectionText.emptyName), ("      ", CollectionText.emptyName), ("\t \n", CollectionText.emptyName),
            ("\u{00A0}\u{200B}", CollectionText.emptyName), (String(repeating: "x", count: 81), CollectionText.nameTooLong),
        ] {
            model.setCollectionDraftName(name)
            model.submitCollectionDraft()
            XCTAssertEqual(model.collectionDraft?.message, message, "« \(name) »")
            XCTAssertNotNil(model.collectionDraft, "la feuille reste ouverte")
            XCTAssertEqual(model.collectionLists.collections, [])
            XCTAssertNil(model.viewScope.activeCollectionID)
        }
        XCTAssertEqual(nameSet(model), try expectedLieuxArchitecture(), "le filtre reste tel quel")
        XCTAssertNil(model.keywordError, "un nom refusé n'est pas une panne : pas de bannière")

        // Un nom pris (casse ignorée) : refusé, rien n'est créé, message sous le champ.
        model.setCollectionDraftName("Architecture")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        model.clearKeywordFilter()
        apply(lieuxArchitecture, in: model)
        model.beginSavingCollection()
        model.setCollectionDraftName("ARCHITECTURE")
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionDraft?.message, CollectionText.nameTaken)
        XCTAssertEqual(model.collectionLists.collections.count, 1)
        XCTAssertNotNil(model.collectionDraft)
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertTrue(model.canSaveCollection, "le filtre est toujours un simple filtre")

        // Corriger le nom : la saisie efface le message, la création réussit.
        model.setCollectionDraftName("Bâtiments")
        XCTAssertNil(model.collectionDraft?.message)
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Architecture", "Bâtiments"])
    }

    func testCancellingTheSheetCreatesNothingAndKeepsTheFilter() async throws {
        let model = await readyModel()
        apply(lieuxArchitecture, in: model)
        try select("gothique.tiff", in: model)
        let selected = model.selectedPhotoID
        let token = model.gridFocusToken
        model.beginSavingCollection()
        model.requestGridFocus()
        XCTAssertEqual(model.gridFocusToken, token, "le focus ne retourne pas à la grille pendant la feuille")
        model.cancelCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        XCTAssertEqual(model.collectionLists.collections, [])
        XCTAssertEqual(model.viewScope.keywordFilter, lieuxArchitecture)
        XCTAssertEqual(model.selectedPhotoID, selected)
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier est rendu à la grille")
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_collection", at: catalogFile), [["0"]])
    }

    func testACatalogFailureOnCreationIsANonModalMessageWithNothingHalfDoneAndTheGridAndDecisionsUntouched() async throws {
        let model = await readyModel()
        try select("gothique.tiff", in: model)
        model.decide(.keep)
        await waitUntil { model.decisionState.decisions.count == 1 }
        apply(lieuxArchitecture, in: model)
        let photosBefore = names(model)
        let decisionsBefore = try dump(Self.untouchedTables)

        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block BEFORE INSERT ON cull_collection BEGIN SELECT RAISE(ABORT, 'écriture refusée'); END", at: catalogFile)
        model.beginSavingCollection()
        model.submitCollectionDraft()

        XCTAssertNil(model.collectionDraft, "la feuille se ferme")
        let message = try XCTUnwrap(model.keywordError)
        XCTAssertTrue(message.hasPrefix("La collection n'a pas pu être enregistrée"), message)
        XCTAssertNil(model.notice, "jamais une alerte modale")
        XCTAssertEqual(model.collectionLists.collections, [])
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertEqual(names(model), photosBefore, "la grille est inchangée")
        XCTAssertEqual(model.viewScope.keywordFilter, lieuxArchitecture)
        XCTAssertEqual(try dump(Self.untouchedTables), decisionsBefore, "décisions, photos et mots-clés inchangés")
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_collection", at: catalogFile), [["0"]])

        // Réversible : la panne levée, la création réussit.
        try TestCatalog.rawExecute("DROP TRIGGER test_block", at: catalogFile)
        model.dismissKeywordError()
        model.beginSavingCollection()
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Architecture"])
    }

    // MARK: - Afficher une collection

    func testSelectingACollectionShowsExactlyTheFilterPhotosInTheSameOrderWithTheSameCounts() async throws {
        let model = await readyModel()
        apply(lieuxArchitecture, in: model)
        let filterPhotos = names(model)
        let filterCount = model.displayedPhotoCount
        save(lieuxArchitecture, in: model)
        model.leaveCollection()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)

        let id = try XCTUnwrap(model.collectionLists.collections.first).id
        let token = model.gridFocusToken
        model.selectCollection(id: id)
        XCTAssertEqual(names(model), filterPhotos, "mêmes photos, même ordre")
        XCTAssertEqual(model.displayedPhotoCount, filterCount)
        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, filterCount, "le nombre de la barre latérale est celui de la grille")
        XCTAssertEqual(model.viewScope.activeCollectionID, id)
        XCTAssertEqual(model.viewScope.keywordFilter, lieuxArchitecture, "la collection applique le filtre de sa règle")
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier est rendu à la grille")

        // Même résultat que le filtre posé « à la main » sur chaque mot-clé enregistré.
        for filter in [architecture, stylesArchitecture, lieux] {
            model.leaveCollection()
            model.clearKeywordFilter()
            let name = "Via \(filter.displayText)"
            save(filter, as: name, in: model)
            let viaFilter = names(model)
            model.leaveCollection()
            model.selectCollection(id: try XCTUnwrap(model.collectionLists.collections.first { $0.collection.name == name }).id)
            XCTAssertEqual(names(model), viaFilter, name)
            XCTAssertEqual(count(of: name, in: model), viaFilter.count, name)
        }
    }

    func testLeavingByTheButtonByClickingTheLibraryOrRemovingTheFilterReturnsTheWholeLibraryKeepingAVisibleSelection() async throws {
        let model = await readyModel()
        save(lieuxArchitecture, in: model)
        let id = try XCTUnwrap(model.viewScope.activeCollectionID)

        for leave in [
            { model.leaveCollection() },                                   // « Quitter la collection » / clic sur la bibliothèque
            { model.clearKeywordFilter() },                                // « Retirer le filtre »
        ] as [() -> Void] {
            model.selectCollection(id: id)
            XCTAssertEqual(model.displayedPhotoCount, 8)
            try select("gothique.tiff", in: model)
            let selected = model.selectedPhotoID
            leave()
            XCTAssertNil(model.viewScope.activeCollectionID)
            XCTAssertNil(model.viewScope.keywordFilter)
            XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
            XCTAssertEqual(model.selectedPhotoID, selected, "la sélection est conservée : sa photo y est")
            XCTAssertEqual(model.collectionLists.collections.count, 1, "la collection n'est pas modifiée")
        }
    }

    func testClickingTheLibraryLeavesACollectionButNeverRemovesAPlainFilter() async throws {
        let model = await readyModel()
        apply(lieuxArchitecture, in: model)
        model.leaveCollection()   // le clic sur la bibliothèque affichée
        XCTAssertEqual(model.viewScope.keywordFilter, lieuxArchitecture, "un simple filtre n'est pas une collection : rien ne change")
        XCTAssertEqual(model.displayedPhotoCount, 8)

        save(lieuxArchitecture, in: model)
        model.leaveCollection()
        XCTAssertNil(model.viewScope.keywordFilter)
    }

    func testChoosingAnotherKeywordInTheListMakesAnOrdinaryFilterAndLeavesTheCollectionUntouched() async throws {
        let model = await readyModel()
        save(lieuxArchitecture, in: model)
        let before = model.collectionLists.collections

        apply(architecture, in: model)
        XCTAssertNil(model.viewScope.activeCollectionID, "plus de collection active")
        XCTAssertEqual(model.viewScope.keywordFilter, architecture)
        XCTAssertEqual(model.displayedPhotoCount, 6)
        XCTAssertTrue(model.canSaveCollection, "c'est un filtre ordinaire : il peut être enregistré à son tour")
        XCTAssertEqual(model.collectionLists.collections, before, "la collection n'est pas modifiée")

        // Même le mot-clé de la collection, choisi dans la liste, est un filtre ordinaire.
        model.selectCollection(id: try XCTUnwrap(before.first).id)
        XCTAssertEqual(model.viewScope.activeCollectionID, before.first?.id)
        apply(lieuxArchitecture, in: model)
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertEqual(model.collectionLists.collections, before)
    }

    func testChangingLibraryHidesTheOthersCollectionsDropsTheActiveOneAndClosesTheSheet() async throws {
        let model = await readyModel()
        await model.add(folder: second.root)
        await waitUntil { model.photos.count == 2 }
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.activeRun == nil }
        let secondID = try XCTUnwrap(model.selectedLibraryID)
        let firstID = try XCTUnwrap(model.libraryList.libraries.first { $0.id != secondID }?.id)
        model.select(libraryID: firstID)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount && model.libraryRun.activeRun == nil }

        save(lieuxArchitecture, in: model)
        await waitUntil { model.collectionLists.collections.count == 1 }
        XCTAssertEqual(model.collectionLists.collections.count, 1)

        // Feuille ouverte au moment du changement : fermée, rien créé.
        model.leaveCollection()
        apply(lieuxArchitecture, in: model)
        model.beginSavingCollection()
        XCTAssertNotNil(model.collectionDraft)
        save(lieuxArchitecture, in: model)   // collection active dans la première
        model.selectCollection(id: try XCTUnwrap(model.collectionLists.collections.first).id)
        model.requestCollectionDeletion(id: try XCTUnwrap(model.collectionLists.collections.first).id)
        XCTAssertNotNil(model.pendingCollectionDeletion)

        model.select(libraryID: secondID)
        XCTAssertEqual(model.collectionLists.collections, [], "les collections de l'autre bibliothèque ne sont pas montrées")
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertNil(model.collectionDraft)
        XCTAssertNil(model.pendingCollectionDeletion)
        XCTAssertNil(model.viewScope.keywordFilter)
        await waitUntil { model.photos.count == 2 }
        XCTAssertEqual(model.collectionLists.collections, [], "même après l'arrivée des photos")
        XCTAssertFalse(model.canSaveCollection)

        // Retour : la collection revient avec la première bibliothèque, sans être active.
        model.select(libraryID: firstID)
        await waitUntil { model.collectionLists.collections.count == 1 }
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Architecture"])
        XCTAssertNil(model.viewScope.activeCollectionID, "jamais conservée pour une autre bibliothèque, ni au retour")
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
    }

    func testCreatingInOneLibraryNeverShowsThatCollectionInAnotherWithTheSameKeyword() async throws {
        let model = await readyModel()
        save(lieuxArchitecture, in: model)
        await model.add(folder: second.root)   // z2 porte aussi « Lieux › Architecture »
        await waitUntil { model.photos.count == 2 && model.libraryRun.activeRun == nil }
        XCTAssertEqual(model.collectionLists.collections, [])
        apply(lieuxArchitecture, in: model)
        XCTAssertEqual(model.displayedPhotoCount, 1)
        save(lieuxArchitecture, in: model)
        XCTAssertEqual(model.collectionLists.collections.map(\.photoCount), [1], "une collection de la seconde bibliothèque ne compte que ses photos")
    }

    // MARK: - Persistance

    func testCollectionsSurviveARelaunchWithTheirNamesRulesAndCountsAndNoFileIsReread() async throws {
        let firstReads = Reads()
        let first = await readyModel(reads: firstReads)
        save(lieuxArchitecture, in: first)
        save(architecture, as: "Architecture seule", in: first)
        await waitUntil { first.collectionLists.collections.count == 2 }
        let expected = first.collectionLists.collections
        XCTAssertEqual(expected.map(\.photoCount), [8, 6])
        let metaBefore = try TestCatalog.rawQuery("SELECT asset_id, read_at FROM src_meta ORDER BY asset_id", at: catalogFile)
        XCTAssertEqual(metaBefore.count, KeywordFixtures.photoCount)
        first.shutDown()

        // Nouveau modèle sur le même catalogue : les collections viennent du catalogue, avant toute lecture.
        let reads = Reads()
        let relaunched = makeModel(reads: reads)
        await relaunched.start()?.value
        await waitUntil { relaunched.collectionLists.collections.count == 2 }
        XCTAssertEqual(relaunched.collectionLists.collections, expected, "mêmes collections, mêmes règles, mêmes nombres")
        XCTAssertNil(relaunched.viewScope.activeCollectionID, "aucun filtre actif au relancement")
        XCTAssertNil(relaunched.viewScope.keywordFilter)
        await waitUntil { relaunched.libraryRun.activeRun == nil && relaunched.photos.count == KeywordFixtures.photoCount }
        XCTAssertEqual(reads.all, [0], "0 fichier relu au relancement")
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT asset_id, read_at FROM src_meta ORDER BY asset_id", at: catalogFile), metaBefore,
                       "aucune photo relue : `read_at` de chacune est inchangé")
        XCTAssertEqual(relaunched.collectionLists.collections, expected)

        // Une collection du catalogue s'affiche en un clic dans le nouveau modèle.
        relaunched.selectCollection(id: try XCTUnwrap(relaunched.collectionLists.collections.first).id)
        XCTAssertEqual(relaunched.displayedPhotoCount, 8)
    }

    func testNothingIsEverWrittenInThePhotoFolderByCreatingRenamingDeletingOrRefreshing() async throws {
        let model = await readyModel()
        let before = try library.snapshot()
        let id = try XCTUnwrap(save(lieuxArchitecture, in: model))
        XCTAssertEqual(try library.snapshot(), before, "créer")
        model.beginRenamingCollection(id: id)
        model.setCollectionDraftName("Bâtiments")
        model.submitCollectionDraft()
        XCTAssertEqual(try library.snapshot(), before, "renommer")
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertEqual(try library.snapshot(), before, "actualiser")
        model.requestCollectionDeletion(id: id)
        model.confirmCollectionDeletion()
        XCTAssertEqual(try library.snapshot(), before, "supprimer")
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.url(".mediahub").path))
    }

    // MARK: - Sélection, aperçu et avance dans une collection

    func testSelectionAndAutomaticAdvanceStayInsideTheCollection() async throws {
        let model = await readyModel()
        model.setAdvanceAfterDecision(true)
        save(lieuxArchitecture, in: model)
        model.leaveCollection()
        // Une photo hors collection est sélectionnée, puis on entre dans la collection : sélection vidée.
        try select("sans-mot-cle.jpg", in: model)
        model.selectCollection(id: try XCTUnwrap(model.collectionLists.collections.first).id)
        XCTAssertNil(model.selectedPhotoID, "la photo n'est pas dans la collection : sélection vidée, sans en choisir une autre")
        XCTAssertNil(model.selectedPhoto)

        let shown = model.displayedPhotos
        XCTAssertEqual(shown.count, 8)
        model.selectedPhotoID = shown[0].id
        let allNext = model.photos[(model.photos.firstIndex { $0.id == shown[0].id } ?? 0) + 1]
        XCTAssertNotEqual(allNext.id, shown[1].id, "point de départ : la photo suivante de la bibliothèque n'est pas celle de la collection")

        model.decide(.keep)
        XCTAssertEqual(model.selectedPhotoID, shown[1].id, "l'avance suit la grille affichée : la collection")
        await waitUntil { model.decisionState.decisions[shown[0].id] == .keep }
        XCTAssertEqual(model.decisionState.decisions[shown[0].id], .keep)
        model.decide(.reject)
        XCTAssertEqual(model.selectedPhotoID, shown[2].id)

        // Dernière photo : elle reste sélectionnée, la décision est enregistrée.
        model.selectedPhotoID = shown[7].id
        model.decide(.maybe)
        XCTAssertEqual(model.selectedPhotoID, shown[7].id)
        await waitUntil { model.decisionState.decisions[shown[7].id] == .maybe }
        XCTAssertEqual(model.decisionState.decisions[shown[7].id], .maybe)
        XCTAssertTrue(shown.allSatisfy { model.photos.map(\.id).contains($0.id) })

        // « Sans décision » n'avance pas.
        model.selectedPhotoID = shown[3].id
        model.decide(.clear)
        XCTAssertEqual(model.selectedPhotoID, shown[3].id)
        XCTAssertEqual(model.viewScope.activeCollectionID, model.collectionLists.collections.first?.id, "décider ne quitte pas la collection")
    }

    func testTheCountersTheFilterMentionAndTheIncompleteWarningAreThoseOfTheFilter() async throws {
        let model = await readyModel()
        save(lieuxArchitecture, in: model)
        XCTAssertTrue(model.keywordReadLimits.isPotentiallyIncomplete, "les fixtures contiennent une image XMP et IPTC")
        XCTAssertNotNil(model.viewScope.keywordFilter, "la barre d'une collection affiche la mention comme celle du filtre")
        XCTAssertNotNil(KeywordFilterText.incomplete(model.keywordReadLimits))
        XCTAssertFalse(model.isFilterResultPartial)
        XCTAssertEqual(
            CollectionText.bar(name: "Architecture", shown: 3, total: 29, partial: true),
            "Collection : Architecture · 3 photos sur 29 · résultat partiel, lecture en cours"
        )
        XCTAssertEqual(CollectionText.announcement(name: "Architecture", shown: 8, total: 29), "Collection Architecture. 8 photos sur 29.")
        XCTAssertEqual(CollectionText.leftAnnouncement(total: 29), "Collection quittée. 29 photos.")
    }

    // MARK: - Suivre les fichiers (story 2)

    func testRefreshingFollowsTheFilesFromEightToSevenWithTheExpectedPhotosAndNoDecisionTouched() async throws {
        let model = await readyModel()
        for (name, action) in [("archi-champs-multiples.jpg", DecisionAction.keep), ("sidecar-seul.jpg", .reject), ("gothique.tiff", .maybe)] {
            try select(name, in: model)
            model.decide(action)
        }
        model.selectedPhotoID = nil
        await waitUntil { model.decisionState.decisions.count == 3 }
        save(lieuxArchitecture, in: model)
        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, 8)
        let decisions = try TestCatalog.rawDecisionRows(at: catalogFile)

        try KeywordFixtures.mutateForRefresh(library)
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil }
        await waitUntil { model.collectionLists.collections.first?.photoCount == 7 && model.displayedPhotoCount == 7 }

        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, 7, "8 → 7, sans autre geste")
        XCTAssertEqual(names(model), [
            "gothique.tiff", "reunion-commune.jpg", "architecture-ambigue.jpg", "sidecar-sans-mot-cle.jpg",
            "deux-sidecars.jpg", "branche-a.jpg", "sans-mot-cle.jpg",
        ].sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }, "deux sortent, une entre")
        XCTAssertEqual(model.viewScope.activeCollectionID, model.collectionLists.collections.first?.id, "la collection reste active")
        XCTAssertEqual(
            CollectionText.bar(name: "Architecture", shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: false),
            "Collection : Architecture · 7 photos sur 29"
        )
        XCTAssertEqual(try TestCatalog.rawDecisionRows(at: catalogFile), decisions, "décisions identiques à l'octet près")
        XCTAssertEqual(model.decisionState.decisions.count, 3)

        // La photo qui entre est bien dans la collection, celle qui sort n'y est plus.
        XCTAssertTrue(nameSet(model).contains("sans-mot-cle.jpg"))
        XCTAssertFalse(nameSet(model).contains("archi-champs-multiples.jpg"))
        XCTAssertFalse(nameSet(model).contains("sidecar-seul.jpg"))
    }

    func testASelectedPhotoLeavingTheCollectionIsClearedWithoutChoosingAnother() async throws {
        let model = await readyModel()
        save(lieuxArchitecture, in: model)
        try select("archi-champs-multiples.jpg", in: model)
        XCTAssertNotNil(model.selectedPhoto)
        try KeywordFixtures.mutateForRefresh(library)
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil }
        await waitUntil { model.displayedPhotoCount == 7 }
        XCTAssertNil(model.selectedPhotoID, "sélection vidée, aperçu vidé, aucune autre photo choisie")
        XCTAssertNil(model.selectedPhoto)
        XCTAssertEqual(model.viewScope.activeCollectionID, model.collectionLists.collections.first?.id)
    }

    func testCountsAreProvisionalWhileReadingThenDefinitive() async throws {
        let reads = Reads()
        let model = await readyModel(reads: reads)
        save(lieuxArchitecture, in: model)
        XCTAssertFalse(model.areCollectionCountsProvisional)
        let row = try XCTUnwrap(model.collectionLists.collections.first)
        XCTAssertEqual(CollectionText.count(row.photoCount, provisional: model.areCollectionCountsProvisional), "8")

        let gate = Gate()
        reads.hold(gate)
        model.refresh()
        await waitUntil { model.libraryRun.keywordIndexing != .idle }
        XCTAssertTrue(model.areCollectionCountsProvisional, "une lecture est en cours")
        XCTAssertEqual(CollectionText.count(row.photoCount, provisional: model.areCollectionCountsProvisional), "8…")
        XCTAssertEqual(CollectionText.rowLabel(row, provisional: true),
                       "Collection intelligente Architecture, règle : mot-clé Lieux › Architecture, nombre provisoire")
        XCTAssertTrue(model.isFilterResultPartial, "la barre dit « résultat partiel » comme pour le filtre")

        await gate.open()
        reads.hold(nil)
        await waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertFalse(model.areCollectionCountsProvisional, "définitif")
        XCTAssertEqual(CollectionText.count(model.collectionLists.collections.first?.photoCount, provisional: false), "8")
    }

    func testACollectionWhoseKeywordDisappearsStaysAtZeroAndSaysSoInsteadOfBeingDeleted() async throws {
        let model = await readyModel()
        save(stylesArchitecture, as: "Styles", in: model)
        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, 2)
        try KeywordFixtures.mutateForRefresh(library)   // plus aucune photo ne porte « Styles › Architecture »
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil }
        await waitUntil { model.displayedPhotoCount == 0 }

        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Styles"], "rien ne se supprime en silence")
        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, 0)
        XCTAssertEqual(CollectionText.count(0, provisional: false), "0")
        XCTAssertEqual(model.viewScope.activeCollectionID, model.collectionLists.collections.first?.id, "la collection reste active")
        XCTAssertEqual(model.displayedPhotos, [])
        XCTAssertEqual(KeywordFilterText.noResult, "Aucune photo ne porte plus ce mot-clé.")
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_collection", at: catalogFile), [["1"]])
        model.leaveCollection()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        XCTAssertEqual(model.collectionLists.collections.count, 1)
    }

    func testDescendantsCountLikeTheFilterAndAParentRuleContainsItsChildren() async throws {
        let model = await readyModel()
        save(lieux, as: "Lieux", in: model)
        let parent = nameSet(model)
        XCTAssertTrue(try expectedLieuxArchitecture().isSubset(of: parent), "une règle sur « Lieux » contient « Lieux › Architecture »")
        XCTAssertEqual(count(of: "Lieux", in: model), parent.count)
        XCTAssertGreaterThanOrEqual(parent.count, 8)
    }

    // MARK: - Règle non reconnue

    func testAnUnrecognizedRuleIsSignalledNeverEvaluatedNeverSelectedButCanBeRenamedAndDeleted() async throws {
        let model = await readyModel()
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let text = #"{"version":2,"match":"any","rules":[{"field":"ai.tag","op":"is","value":["Lieux","Architecture"]}]}"#
        try TestCatalog.rawExecute("""
            INSERT INTO cull_collection (library_id, name, name_key, kind, rule_version, rule_json, created_at)
            VALUES (\(libraryID), 'Future', 'future', 'smart', 2, '\(text)', 5)
            """, at: catalogFile)
        model.select(libraryID: libraryID, restart: true)   // l'observation relit le catalogue
        await waitUntil { model.collectionLists.collections.count == 1 }

        let row = try XCTUnwrap(model.collectionLists.collections.first)
        XCTAssertEqual(row.collection.rule, .unrecognized)
        XCTAssertNil(row.photoCount, "pas de nombre : jamais évaluée")
        XCTAssertNil(CollectionText.count(row.photoCount, provisional: false))
        XCTAssertEqual(CollectionText.ruleLine(row.collection.rule), "Règle non reconnue")
        XCTAssertEqual(CollectionText.rowLabel(row, provisional: false), "Collection intelligente Future, règle non reconnue")

        model.selectCollection(id: row.id)
        XCTAssertNil(model.viewScope.activeCollectionID, "pas cliquable pour afficher")
        XCTAssertNil(model.viewScope.keywordFilter, "aucun filtre n'est appliqué")
        XCTAssertNil(model.keywordError, "aucune erreur propre à une règle non reconnue")

        let rule = "SELECT rule_version, rule_json FROM cull_collection"
        let stored = try TestCatalog.rawQuery(rule, at: catalogFile)
        XCTAssertEqual(stored, [["2", text]])
        model.beginRenamingCollection(id: row.id)
        model.setCollectionDraftName("Future renommée")
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Future renommée"])
        XCTAssertEqual(try TestCatalog.rawQuery(rule, at: catalogFile), stored, "renommer ne réécrit pas la règle")

        model.requestCollectionDeletion(id: row.id)
        model.confirmCollectionDeletion()
        XCTAssertEqual(model.collectionLists.collections, [])
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_collection", at: catalogFile), [["0"]])
    }

    func testAnAbsentLibraryShowsItsCollectionsAndCountsFromTheCatalogWithoutAnyCollectionError() async throws {
        let first = await readyModel()
        save(lieuxArchitecture, in: first)
        first.shutDown()

        let relaunched = makeModel(idle: true, folders: AbsentFolderAccess())
        await relaunched.start()?.value
        await waitUntil { relaunched.selectedLibrary?.state == .missing && relaunched.collectionLists.collections.count == 1 }
        XCTAssertEqual(relaunched.selectedLibrary?.state, .missing)
        XCTAssertEqual(relaunched.collectionLists.collections.map(\.collection.name), ["Architecture"])
        XCTAssertEqual(relaunched.collectionLists.collections.first?.photoCount, 8, "le nombre vient du catalogue")
        XCTAssertNil(relaunched.keywordError)
        XCTAssertNil(relaunched.notice)
        relaunched.selectCollection(id: try XCTUnwrap(relaunched.collectionLists.collections.first).id)
        XCTAssertEqual(relaunched.displayedPhotoCount, 8, "les photos connues restent listées, indisponibles")
    }

    // MARK: - Renommer (story 3)

    func testRenamingChangesOnlyTheNameAndSurvivesARelaunchWithTheSameRuleAndPhotos() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(save(lieuxArchitecture, in: model))
        let photosBefore = names(model)
        let ruleBefore = try XCTUnwrap(model.collectionLists.collections.first).collection.rule
        let tables = try dump(Self.untouchedTables)

        model.beginRenamingCollection(id: id)
        XCTAssertEqual(model.collectionDraft?.name, "Architecture", "nom actuel pré-rempli")
        XCTAssertEqual(model.collectionDraft?.mode, .rename(id: id))
        model.setCollectionDraftName("  Architectures  ")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Architectures"])
        XCTAssertEqual(model.collectionLists.collections.first?.collection.rule, ruleBefore)
        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, 8)
        XCTAssertEqual(names(model), photosBefore, "les photos de la collection active ne changent pas")
        XCTAssertEqual(model.viewScope.activeCollectionID, id)
        XCTAssertEqual(try dump(Self.untouchedTables), tables)

        model.shutDown()
        let relaunched = makeModel(idle: true)
        await relaunched.start()?.value
        await waitUntil { relaunched.collectionLists.collections.count == 1 }
        XCTAssertEqual(relaunched.collectionLists.collections.map(\.collection.name), ["Architectures"], "le nouveau nom survit au relancement")
        XCTAssertEqual(relaunched.collectionLists.collections.first?.collection.rule, ruleBefore)
    }

    func testRenamingRefusesAnEmptyOrTakenNameKeepsTheOldNameAndAllowsTheCaseOfItsOwn() async throws {
        let model = await readyModel()
        let first = try XCTUnwrap(save(lieuxArchitecture, in: model))
        save(architecture, as: "Autre", in: model)

        model.beginRenamingCollection(id: first)
        model.setCollectionDraftName("   ")
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionDraft?.message, CollectionText.emptyName)
        model.setCollectionDraftName("autre")
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionDraft?.message, CollectionText.nameTaken, "casse ignorée")
        XCTAssertNotNil(model.collectionDraft, "la feuille reste ouverte")
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Architecture", "Autre"], "l'ancien nom reste")

        model.setCollectionDraftName("ARCHITECTURE")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft, "ne changer que la casse de son propre nom est permis")
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["ARCHITECTURE", "Autre"])

        model.beginRenamingCollection(id: first)
        model.cancelCollectionDraft()
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["ARCHITECTURE", "Autre"], "annuler ne change rien")
    }

    // MARK: - Supprimer (story 3)

    func testDeletionAsksFirstCancellingChangesNothingAndConfirmingDeletesOnlyTheCollection() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(save(lieuxArchitecture, in: model))
        model.leaveCollection()

        model.requestCollectionDeletion(id: id)
        XCTAssertEqual(model.pendingCollectionDeletion?.name, "Architecture")
        XCTAssertEqual(model.collectionLists.collections.count, 1, "rien n'est supprimé avant la confirmation")
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_collection", at: catalogFile), [["1"]])
        XCTAssertEqual(CollectionText.deletionTitle("Architecture"), "Supprimer la collection « Architecture » ?")
        XCTAssertEqual(CollectionText.deletionMessage, "Les photos, leurs décisions et leurs mots-clés ne sont pas touchés.")

        let token = model.gridFocusToken
        model.requestGridFocus()
        XCTAssertEqual(model.gridFocusToken, token, "pas de focus rendu à la grille pendant la confirmation")
        model.cancelCollectionDeletion()
        XCTAssertNil(model.pendingCollectionDeletion)
        XCTAssertEqual(model.collectionLists.collections.count, 1, "annuler ne change rien")
        XCTAssertGreaterThan(model.gridFocusToken, token)

        model.requestCollectionDeletion(id: id)
        model.confirmCollectionDeletion()
        XCTAssertNil(model.pendingCollectionDeletion)
        XCTAssertEqual(model.collectionLists.collections, [])
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT COUNT(*) FROM cull_collection", at: catalogFile), [["0"]])
    }

    func testDeletingTheActiveCollectionReturnsTheWholeLibraryAndKeepsAVisibleSelection() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(save(lieuxArchitecture, in: model))
        try select("gothique.tiff", in: model)
        let selected = model.selectedPhotoID
        model.requestCollectionDeletion(id: id)
        model.confirmCollectionDeletion()
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertNil(model.viewScope.keywordFilter)
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        XCTAssertEqual(model.selectedPhotoID, selected)
    }

    func testDeletingNeverTouchesPhotosDecisionsKeywordsOrFilesAndTheSameFilterGivesTheSameResult() async throws {
        let model = await readyModel()
        for (name, action) in [("gothique.tiff", DecisionAction.keep), ("branche-a.jpg", .reject), ("casse.jpg", .maybe)] {
            try select(name, in: model)
            model.decide(action)
        }
        model.selectedPhotoID = nil
        await waitUntil { model.decisionState.decisions.count == 3 }
        let id = try XCTUnwrap(save(lieuxArchitecture, in: model))
        let inCollection = names(model)
        let tables = try dump(Self.untouchedTables)
        let folder = try library.snapshot()
        let decisions = model.decisionState.decisions

        model.requestCollectionDeletion(id: id)
        model.confirmCollectionDeletion()
        XCTAssertEqual(try dump(Self.untouchedTables), tables, "cull_decision, src_asset et mots-clés : identiques à l'octet près")
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount, "les 29 photos sont là")
        XCTAssertEqual(model.decisionState.decisions, decisions)
        XCTAssertEqual(try library.snapshot(), folder, "empreinte du dossier identique")

        // La collection ne contenait rien d'autre que sa règle : le même filtre donne le même résultat.
        apply(lieuxArchitecture, in: model)
        XCTAssertEqual(names(model), inCollection)
        XCTAssertEqual(model.displayedPhotoCount, 8)
    }

    func testACatalogFailureOnRenamingOrDeletionKeepsEverythingAndSaysSo() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(save(lieuxArchitecture, in: model))
        let before = try dump(["cull_collection"])

        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block_update BEFORE UPDATE ON cull_collection BEGIN SELECT RAISE(ABORT, 'écriture refusée'); END", at: catalogFile)
        model.beginRenamingCollection(id: id)
        model.setCollectionDraftName("Autre nom")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        XCTAssertTrue(try XCTUnwrap(model.keywordError).hasPrefix("La collection n'a pas pu être renommée"))
        XCTAssertNil(model.notice, "jamais une alerte modale")
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Architecture"], "le nom n'a pas changé")
        XCTAssertEqual(try dump(["cull_collection"]), before)
        try TestCatalog.rawExecute("DROP TRIGGER test_block_update", at: catalogFile)
        model.dismissKeywordError()

        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block_delete BEFORE DELETE ON cull_collection BEGIN SELECT RAISE(ABORT, 'suppression refusée'); END", at: catalogFile)
        model.requestCollectionDeletion(id: id)
        model.confirmCollectionDeletion()
        XCTAssertNil(model.pendingCollectionDeletion)
        XCTAssertTrue(try XCTUnwrap(model.keywordError).contains("n'a pas pu être supprimée"))
        XCTAssertTrue(try XCTUnwrap(model.keywordError).contains("Elle est conservée"))
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Architecture"])
        XCTAssertEqual(model.viewScope.activeCollectionID, id, "la collection active reste active")
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertEqual(try dump(["cull_collection"]), before)
    }

    func testDeletingACollectionAlreadyGoneIsNotAnError() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(save(lieuxArchitecture, in: model))
        model.leaveCollection()
        model.requestCollectionDeletion(id: id)
        try TestCatalog.rawExecute("DELETE FROM cull_collection", at: catalogFile)   // supprimée ailleurs entre-temps
        model.confirmCollectionDeletion()
        XCTAssertNil(model.keywordError)
        XCTAssertEqual(model.collectionLists.collections, [])
    }
}

/// Dossier introuvable : la bibliothèque est « absente », ses photos et ses collections restent lisibles.
private struct AbsentFolderAccess: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant { try OpenFolderAccess().makeGrant(for: url) }
    func open(_ library: Bibliotheque) -> FolderAccessOutcome { .unavailable(.missing) }
}
