import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Collections manuelles vues du modèle réel (slice 005) : création, ajout, retrait, affichage
/// exclusif, sortie sans filtre, voisine après retrait, renommage, suppression, photos introuvables
/// et dossier inaccessible, régressions des collections intelligentes, des filtres, de la sélection
/// et de l'avance automatique. Les 29 photos de `KeywordFixtures.populate` sont lues par le vrai
/// indexeur ; dossiers, catalogue et préférences sont temporaires. Aucune touche système.
@MainActor
final class ManualCollectionModelTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var second: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""
    /// Slice 008 : le vrai observateur par défaut ; un test peut simuler un volume sans identifiant de fichier.
    private var fileObserver: any FileObserving = SystemFileObserver()

    private let lieuxArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Lieux", "Architecture"]), components: ["Lieux", "Architecture"]
    )

    private var catalogFile: URL { support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName) }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-manual-model-\(UUID().uuidString)")
        preferencesName = "culling-test-manual-model-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-manual-model")
        second = try TemporaryLibrary(prefix: "culling-manual-model-other")
        try KeywordFixtures.populate(library)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Autre"]), shade: 0.3), to: "z1.jpg", in: second)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Autre"]), shade: 0.4), to: "z2.jpg", in: second)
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

    private func makeModel(folders: FolderAccessing = OpenFolderAccess()) -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: folders, preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { KeywordIndexer(catalog: $0) },
            chooseFolder: { nil }
        )
        model.fileObserver = fileObserver
        models.append(model)
        return model
    }

    private func readyModel() async -> AppModel {
        let model = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount && model.libraryRun.activeRun == nil }
        await waitUntil { model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount)
        return model
    }

    /// Crée une collection manuelle vide par la feuille du « + ».
    @discardableResult
    private func createManual(_ name: String, in model: AppModel) -> Int64? {
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName(name)
        model.submitCollectionDraft()
        return model.collectionLists.manualCollections.first { $0.collection.name == name }?.id
    }

    private func select(_ path: String, in model: AppModel) throws {
        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    private func photoID(_ path: String, in model: AppModel) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == path }, path).id
    }

    private func add(_ path: String, to collection: Int64, in model: AppModel) throws {
        try select(path, in: model)
        model.addSelectedPhoto(toCollection: collection)
    }

    private func summary(_ id: Int64, in model: AppModel) -> ManualCollectionSummary? {
        model.collectionLists.manualCollections.first { $0.id == id }
    }

    private func shown(_ model: AppModel) -> [String] { model.displayedPhotos.map(\.relativePath) }

    private func rows(_ table: String) throws -> [[String]] {
        try TestCatalog.rawQuery("SELECT * FROM \(table) ORDER BY 1, 2", at: catalogFile)
    }

    private static let untouched = ["cull_decision", "src_asset", "src_root", "src_meta", "src_keyword", "src_tag"]

    private func dump(_ tables: [String] = untouched) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try rows(table) }
        return result
    }

    /// Trois photos de la bibliothèque, dans l'ordre de la grille, rangées dans une collection.
    private func fillThree(_ model: AppModel, name: String = "À imprimer") throws -> (id: Int64, paths: [String]) {
        let id = try XCTUnwrap(createManual(name, in: model))
        let paths = Array(model.photos.map(\.relativePath).enumerated().filter { [2, 5, 9].contains($0.offset) }.map(\.element))
        XCTAssertEqual(paths.count, 3)
        for path in paths { try add(path, to: id, in: model) }
        return (id, paths)
    }

    // MARK: - Créer

    func testPlusCreatesAnEmptyCollectionWithoutChangingTheViewAndReturnsTheKeyboardToTheGrid() async throws {
        let model = await readyModel()
        let token = model.gridFocusToken
        let before = try dump()
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        XCTAssertNotNil(model.collectionDraft)
        XCTAssertEqual(model.gridFocusToken, token, "feuille ouverte : le focus n'est pas rendu à la grille")
        model.requestGridFocus()
        XCTAssertEqual(model.gridFocusToken, token, "la garde refuse pendant la feuille : les lettres sont du texte")
        model.setCollectionDraftName("  À imprimer ")
        model.submitCollectionDraft()

        XCTAssertNil(model.collectionDraft)
        XCTAssertEqual(model.collectionLists.manualCollections.map(\.collection.name), ["À imprimer"])
        XCTAssertEqual(model.collectionLists.manualCollections.first?.presentCount, 0)
        XCTAssertNil(model.viewScope.activeCollectionID, "créée, pas affichée d'office")
        XCTAssertNil(model.viewScope.memberPhotoIDs)
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        XCTAssertGreaterThan(model.gridFocusToken, token, "feuille fermée : le clavier revient à la grille")
        XCTAssertEqual(try dump(), before, "ni photo, ni décision, ni mot-clé touchés")
    }

    func testNewCollectionFromAPhotoCapturesThePhotoAndCreatesAndFillsInOneStep() async throws {
        let model = await readyModel()
        try select("sans-mot-cle.jpg", in: model)
        let captured = try XCTUnwrap(model.selectedPhotoID)
        model.beginCreatingManualCollection(addingSelectedPhoto: true)
        // La sélection change pendant la feuille : la photo capturée à l'ouverture est celle qui entre.
        model.selectedPhotoID = model.photos.first { $0.id != captured }?.id
        model.setCollectionDraftName("Favoris")
        model.submitCollectionDraft()

        let created = try XCTUnwrap(model.collectionLists.manualCollections.first { $0.collection.name == "Favoris" })
        XCTAssertEqual(created.presentCount, 1)
        XCTAssertEqual(try TestCatalog.rawQuery("SELECT asset_id FROM cull_member", at: catalogFile), [[String(captured)]])
        XCTAssertNil(model.viewScope.activeCollectionID, "la vue ne change pas")
    }

    func testNewCollectionFromAPhotoNeedsASelectedPhotoAndIsRefusedAtomicallyWhenThePhotoIsGone() async throws {
        let model = await readyModel()
        model.selectedPhotoID = nil
        model.beginCreatingManualCollection(addingSelectedPhoto: true)
        XCTAssertNil(model.collectionDraft, "sans photo sélectionnée, rien à capturer")

        try select("sans-mot-cle.jpg", in: model)
        let goneID = try XCTUnwrap(model.selectedPhotoID)
        model.beginCreatingManualCollection(addingSelectedPhoto: true)
        model.setCollectionDraftName("Fantôme")
        try TestCatalog.rawExecute("DELETE FROM src_asset WHERE id = \(goneID)", at: catalogFile)
        model.submitCollectionDraft()

        XCTAssertNil(model.collectionDraft)
        XCTAssertNotNil(model.keywordError, "message non modal")
        XCTAssertTrue(model.collectionLists.manualCollections.isEmpty, "rien n'est créé quand l'ajout échoue")
        XCTAssertEqual(try rows("cull_collection"), [])
        XCTAssertEqual(try rows("cull_member"), [])
    }

    func testNamesAreRefusedWithTheSheetStayingOpenAndAreUniqueAcrossBothTypes() async throws {
        let model = await readyModel()
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("   ")
        model.submitCollectionDraft()
        XCTAssertNotNil(model.collectionDraft, "nom vide : la feuille reste ouverte")
        XCTAssertNotNil(model.collectionDraft?.message)
        model.cancelCollectionDraft()

        createManual("Architecture", in: model)
        XCTAssertEqual(model.collectionLists.manualCollections.count, 1)
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("architecture")
        model.submitCollectionDraft()
        XCTAssertNotNil(model.collectionDraft?.message, "même nom à la casse près : refusé")
        model.cancelCollectionDraft()

        // Une collection intelligente prend le nom « Bâtiments » : une manuelle ne peut plus le prendre.
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        model.beginSavingCollection()
        model.setCollectionDraftName("Bâtiments")
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["Bâtiments"])
        model.leaveCollection()
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("bâtiments")
        model.submitCollectionDraft()
        XCTAssertNotNil(model.collectionDraft?.message, "nom pris par une collection intelligente")
        model.cancelCollectionDraft()
        // Et dans l'autre sens : une intelligente ne prend pas le nom d'une manuelle.
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        model.beginSavingCollection()
        model.setCollectionDraftName("ARCHITECTURE")
        model.submitCollectionDraft()
        XCTAssertNotNil(model.collectionDraft?.message, "nom pris par une collection manuelle")
        model.cancelCollectionDraft()
        XCTAssertEqual(model.collectionLists.collections.count, 1)
        XCTAssertEqual(model.collectionLists.manualCollections.count, 1)
    }

    func testClosingTheSheetOrChangingLibraryCreatesNothing() async throws {
        let model = await readyModel()
        await model.add(folder: second.root)
        await waitUntil { model.photos.count == 2 }
        let secondID = try XCTUnwrap(model.selectedLibraryID)
        model.select(libraryID: try XCTUnwrap(model.libraryList.libraries.first { $0.id != secondID }).id)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount }

        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Orpheline")
        model.select(libraryID: secondID)
        XCTAssertNil(model.collectionDraft, "changer de bibliothèque ferme la feuille")
        model.submitCollectionDraft()
        XCTAssertEqual(try rows("cull_collection"), [])
    }

    // MARK: - Ajouter

    func testAddingKeepsTheSelectionTheViewAndTheDecisionsAndNeverDuplicates() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(createManual("À imprimer", in: model))
        try select("sans-mot-cle.jpg", in: model)
        model.decide(.keep)
        await waitUntil { model.selectedDecision == .keep }
        let selected = model.selectedPhotoID
        let before = try dump()
        let token = model.gridFocusToken

        model.addSelectedPhoto(toCollection: id)
        XCTAssertEqual(model.selectedPhotoID, selected, "la sélection ne change pas")
        XCTAssertNil(model.viewScope.activeCollectionID, "la vue ne change pas")
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        XCTAssertEqual(model.collectionLists.membershipCollectionIDs, [id])
        XCTAssertEqual(model.selectedPhotoCollections.map(\.collection.name), ["À imprimer"])
        XCTAssertEqual(summary(id, in: model)?.presentCount, 1)
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier revient à la grille")
        XCTAssertEqual(try dump(), before, "aucune décision, aucun fichier, aucun mot-clé modifiés")

        model.addSelectedPhoto(toCollection: id)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 1, "pas de doublon")
        XCTAssertEqual(try rows("cull_member").count, 1)
        XCTAssertNil(model.keywordError)
    }

    func testAPhotoMayBeInSeveralCollectionsAndOnlyItsOwnAreShown() async throws {
        let model = await readyModel()
        let first = try XCTUnwrap(createManual("Bêta", in: model))
        let other = try XCTUnwrap(createManual("Alpha", in: model))
        _ = try XCTUnwrap(createManual("Vide", in: model))
        try add("sans-mot-cle.jpg", to: first, in: model)
        try add("sans-mot-cle.jpg", to: other, in: model)
        XCTAssertEqual(model.selectedPhotoCollections.map(\.collection.name), ["Alpha", "Bêta"], "par nom")
        XCTAssertEqual(model.manualCollectionChoices.map(\.collection.name), ["Alpha", "Bêta", "Vide"])

        let different = try XCTUnwrap(model.photos.first { $0.id != model.selectedPhotoID })
        model.selectedPhotoID = different.id
        XCTAssertTrue(model.collectionLists.membershipCollectionIDs.isEmpty, "les collections de la photo précédente ne restent pas")
        XCTAssertTrue(model.selectedPhotoCollections.isEmpty)
    }

    func testSmartCollectionsAreNeverOfferedAndNeverReceiveAPhoto() async throws {
        let model = await readyModel()
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        model.beginSavingCollection()
        model.setCollectionDraftName("Bâtiments")
        model.submitCollectionDraft()
        let smart = try XCTUnwrap(model.viewScope.activeCollectionID)
        model.leaveCollection()
        XCTAssertTrue(model.manualCollectionChoices.isEmpty)
        XCTAssertTrue(model.collectionLists.manualCollections.isEmpty)

        try select("sans-mot-cle.jpg", in: model)
        model.addSelectedPhoto(toCollection: smart)
        XCTAssertNotNil(model.keywordError, "refusé, message non modal")
        XCTAssertEqual(try rows("cull_member"), [])
    }

    func testAPhotoInAnInaccessibleFolderCanStillBeAddedAndRemoved() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(createManual("Hors ligne", in: model))
        try select("sans-mot-cle.jpg", in: model)
        let before = try dump()
        let moved = library.root.deletingLastPathComponent().appendingPathComponent("moved-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: library.root, to: moved)
        defer { try? FileManager.default.moveItem(at: moved, to: library.root) }
        model.addSelectedPhoto(toCollection: id)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 1, "ajout au catalogue seul")
        model.removeSelectedPhoto(fromCollection: id)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 0)
        XCTAssertEqual(try dump(), before)
    }

    // MARK: - Afficher

    func testDisplayingACollectionShowsExactlyItsMembersInLibraryOrderAndIsExclusive() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        XCTAssertEqual(model.displayedPhotoCount, 8)

        model.selectManualCollection(id: id)
        XCTAssertEqual(shown(model), paths, "exactement les membres, dans l'ordre de la bibliothèque")
        XCTAssertEqual(shown(model), model.photos.map(\.relativePath).filter(Set(paths).contains))
        XCTAssertNil(model.viewScope.keywordFilter, "vue exclusive : le filtre est remplacé")
        XCTAssertEqual(model.activeManualCollection?.id, id)
        XCTAssertNil(model.activeCollection)
        XCTAssertEqual(model.displayedPhotoCount, summary(id, in: model)?.presentCount, "grille == nombre")

        // Un filtre ordinaire remplace la collection manuelle (qui n'est pas modifiée).
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        XCTAssertNil(model.activeManualCollection)
        XCTAssertNil(model.viewScope.memberPhotoIDs)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 3)

        // Une collection intelligente aussi.
        model.beginSavingCollection()
        model.setCollectionDraftName("Bâtiments")
        model.submitCollectionDraft()
        model.selectManualCollection(id: id)
        XCTAssertNil(model.activeCollection)
        let smart = try XCTUnwrap(model.collectionLists.collections.first)
        model.selectCollection(id: smart.id)
        XCTAssertEqual(model.viewScope.activeCollectionID, smart.id)
        XCTAssertNil(model.viewScope.memberPhotoIDs, "la collection intelligente remplace la manuelle")
        XCTAssertEqual(model.displayedPhotoCount, 8)
    }

    func testASelectedPhotoThatIsNotAMemberIsClearedWithoutChoosingAnotherOne() async throws {
        let model = await readyModel()
        let (id, _) = try fillThree(model)
        try select("sans-mot-cle.jpg", in: model)
        model.selectManualCollection(id: id)
        XCTAssertNil(model.selectedPhotoID)
        XCTAssertNil(model.selectedPhoto)
    }

    func testLeavingAManualCollectionWithoutAnyKeywordFilterReturnsTheWholeLibraryAndKeepsTheSelection() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        model.selectManualCollection(id: id)
        XCTAssertNil(model.viewScope.keywordFilter, "cas du piège : aucun filtre")
        model.selectedPhotoID = try photoID(paths[1], in: model)

        model.leaveCollection()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount, "toute la bibliothèque revient")
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertNil(model.viewScope.memberPhotoIDs)
        XCTAssertEqual(model.selectedPhotoID, try photoID(paths[1], in: model), "sélection conservée : sa photo est visible")

        model.selectManualCollection(id: id)
        model.clearKeywordFilter()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount, "« Retirer le filtre » quitte aussi la collection")
        model.selectManualCollection(id: id)
        model.leaveCollection()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount, "la ligne de la bibliothèque (leaveCollection) aussi")
    }

    func testAnEmptyCollectionShowsAnEmptyGridAndIsNeverDeletedByItself() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(createManual("Vide", in: model))
        model.selectManualCollection(id: id)
        XCTAssertTrue(model.displayedPhotos.isEmpty)
        XCTAssertNotNil(model.activeManualCollection)
        XCTAssertEqual(model.collectionLists.manualCollections.count, 1)
        model.leaveCollection()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
    }

    func testChangingLibraryLeavesTheCollectionAndMembershipsStayPerLibrary() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        let firstLibrary = try XCTUnwrap(model.selectedLibraryID)
        model.selectManualCollection(id: id)
        model.selectedPhotoID = try photoID(paths[0], in: model)

        await model.add(folder: second.root)
        await waitUntil { model.photos.count == 2 }
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertNil(model.viewScope.memberPhotoIDs)
        XCTAssertTrue(model.collectionLists.manualCollections.isEmpty, "les collections sont celles de la bibliothèque affichée")
        XCTAssertTrue(model.selectedPhotoCollections.isEmpty)

        let foreign = try XCTUnwrap(model.photos.first)
        model.selectedPhotoID = foreign.id
        model.addSelectedPhoto(toCollection: id)
        XCTAssertNotNil(model.keywordError, "la collection d'une autre bibliothèque est refusée")
        XCTAssertEqual(try rows("cull_member").count, 3)

        model.select(libraryID: firstLibrary)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount }
        XCTAssertEqual(model.collectionLists.manualCollections.map(\.id), [id])
        XCTAssertNil(model.viewScope.activeCollectionID)
    }

    // MARK: - Retirer

    func testRemovingTheSelectedPhotoOfTheDisplayedCollectionSelectsTheNextThenThePreviousThenNothing() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        model.setAdvanceAfterDecision(true)
        model.selectManualCollection(id: id)
        let before = try dump()
        let token = model.gridFocusToken

        // Au milieu : la suivante de la grille.
        model.selectedPhotoID = try photoID(paths[1], in: model)
        model.removeSelectedPhotoFromActiveCollection()
        XCTAssertEqual(shown(model), [paths[0], paths[2]])
        XCTAssertEqual(model.selectedPhotoID, try photoID(paths[2], in: model), "la suivante, l'avance automatique n'intervient pas")
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier revient à la grille")
        XCTAssertEqual(summary(id, in: model)?.presentCount, 2)

        // La dernière : la précédente.
        model.removeSelectedPhoto(fromCollection: id)
        XCTAssertEqual(shown(model), [paths[0]])
        XCTAssertEqual(model.selectedPhotoID, try photoID(paths[0], in: model), "à défaut de suivante, la précédente")

        // La seule : aucune.
        model.removeSelectedPhoto(fromCollection: id)
        XCTAssertTrue(model.displayedPhotos.isEmpty)
        XCTAssertNil(model.selectedPhotoID, "à défaut de voisine, aucune")
        XCTAssertNotNil(model.activeManualCollection, "la collection vide reste affichée, jamais supprimée d'office")
        XCTAssertEqual(try dump(), before, "aucune décision n'est écrite, aucune photo touchée")
        XCTAssertTrue(model.decisionState.decisions.isEmpty)
    }

    func testRemovingFromTheBlockOfAnotherCollectionOrFromAnotherViewChangesNeitherSelectionNorView() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        let other = try XCTUnwrap(createManual("Autre", in: model))
        try add(paths[1], to: other, in: model)

        model.selectManualCollection(id: id)
        model.selectedPhotoID = try photoID(paths[1], in: model)
        model.removeSelectedPhoto(fromCollection: other)
        XCTAssertEqual(model.selectedPhotoID, try photoID(paths[1], in: model), "autre collection : la sélection ne bouge pas")
        XCTAssertEqual(shown(model), paths)
        XCTAssertEqual(summary(other, in: model)?.presentCount, 0)

        model.leaveCollection()
        model.selectedPhotoID = try photoID(paths[1], in: model)
        model.removeSelectedPhoto(fromCollection: id)
        XCTAssertEqual(model.selectedPhotoID, try photoID(paths[1], in: model), "vue de la bibliothèque : la sélection ne bouge pas")
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 2)
    }

    func testRemovingKeepsTheDecisionKeywordsAndOtherCollectionsOfThePhoto() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        let other = try XCTUnwrap(createManual("Autre", in: model))
        try add(paths[0], to: other, in: model)
        model.decide(.maybe)
        await waitUntil { model.selectedDecision == .maybe }
        let before = try dump()

        model.removeSelectedPhoto(fromCollection: id)
        XCTAssertEqual(model.selectedDecision, .maybe)
        XCTAssertEqual(model.collectionLists.membershipCollectionIDs, [other])
        XCTAssertEqual(try dump(), before)
    }

    // MARK: - Renommer et supprimer

    func testRenamingKeepsTheMembersAndSupportsBothTypesWithOneNamespace() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        model.beginRenamingCollection(id: id)
        XCTAssertEqual(model.collectionDraft?.name, "À imprimer", "champ pré-rempli")
        model.setCollectionDraftName("À IMPRIMER")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft, "changer seulement la casse est permis")
        model.beginRenamingCollection(id: id)
        model.setCollectionDraftName("Tirages")
        model.submitCollectionDraft()
        XCTAssertEqual(model.collectionLists.manualCollections.map(\.collection.name), ["Tirages"])
        model.selectManualCollection(id: id)
        XCTAssertEqual(shown(model), paths)

        let second = try XCTUnwrap(createManual("Autre", in: model))
        model.beginRenamingCollection(id: second)
        model.setCollectionDraftName("tirages")
        model.submitCollectionDraft()
        XCTAssertNotNil(model.collectionDraft?.message, "nom pris : refusé")
    }

    func testDeletingTheDisplayedCollectionReturnsTheLibraryAndOnlyItsMembershipsDisappear() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        let other = try XCTUnwrap(createManual("Autre", in: model))
        try add(paths[0], to: other, in: model)
        try add(paths[1], to: other, in: model)
        model.selectManualCollection(id: id)
        let photosBefore = try dump()

        model.requestCollectionDeletion(id: id)
        XCTAssertTrue(model.isDeletionPendingForManualCollection)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 3, "rien n'est supprimé avant la confirmation")
        model.cancelCollectionDeletion()
        XCTAssertEqual(summary(id, in: model)?.presentCount, 3, "annuler ne change rien")

        model.requestCollectionDeletion(id: id)
        model.confirmCollectionDeletion()
        XCTAssertNil(model.viewScope.activeCollectionID)
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount, "toute la bibliothèque revient")
        XCTAssertEqual(model.collectionLists.manualCollections.map(\.id), [other])
        XCTAssertEqual(summary(other, in: model)?.presentCount, 2, "les autres collections sont intactes")
        XCTAssertEqual(try rows("cull_member").count, 2)
        XCTAssertEqual(try dump(), photosBefore)

        let recreated = try XCTUnwrap(createManual("À imprimer", in: model))
        XCTAssertNotEqual(recreated, id)
        XCTAssertEqual(summary(recreated, in: model)?.presentCount, 0, "recréer le même nom donne une collection vide")
    }

    func testDeletingACollectionThatIsNotDisplayedLeavesTheActiveViewUntouched() async throws {
        let model = await readyModel()
        let (shownID, paths) = try fillThree(model)
        let other = try XCTUnwrap(createManual("Autre", in: model))
        model.selectManualCollection(id: shownID)
        model.selectedPhotoID = try photoID(paths[1], in: model)

        model.requestCollectionDeletion(id: other)
        model.confirmCollectionDeletion()
        XCTAssertEqual(model.viewScope.activeCollectionID, shownID)
        XCTAssertEqual(shown(model), paths)
        XCTAssertEqual(model.selectedPhotoID, try photoID(paths[1], in: model))

        // Même chose avec un filtre actif : une collection manuelle supprimée ne le retire pas.
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        let third = try XCTUnwrap(createManual("Troisième", in: model))
        model.requestCollectionDeletion(id: third)
        model.confirmCollectionDeletion()
        XCTAssertNotNil(model.viewScope.keywordFilter)
        XCTAssertEqual(model.displayedPhotoCount, 8)
    }

    // MARK: - Échec du catalogue

    func testACatalogFailureLeavesNothingHalfDoneNoEmptyCollectionAndAnUnchangedGrid() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(createManual("Existante", in: model))
        try select("sans-mot-cle.jpg", in: model)
        let selected = model.selectedPhotoID
        let decisions = model.decisionState.decisions
        let before = try dump(Self.untouched + ["cull_collection", "cull_member"])

        // Création + ajout : l'ajout échoue, la collection n'est pas laissée vide.
        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block_member BEFORE INSERT ON cull_member BEGIN SELECT RAISE(ABORT, 'écriture refusée'); END", at: catalogFile)
        model.beginCreatingManualCollection(addingSelectedPhoto: true)
        model.setCollectionDraftName("Échec")
        model.submitCollectionDraft()
        XCTAssertNotNil(model.collectionDraft?.message ?? model.keywordError, "message, jamais d'alerte modale")
        model.cancelCollectionDraft()
        XCTAssertFalse(model.collectionLists.manualCollections.contains { $0.collection.name == "Échec" }, "aucune collection vide laissée")

        // Ajout simple refusé.
        model.addSelectedPhoto(toCollection: id)
        XCTAssertNotNil(model.keywordError)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 0)
        XCTAssertEqual(model.collectionLists.membershipCollectionIDs, [])
        XCTAssertEqual(model.selectedPhotoID, selected)
        XCTAssertEqual(model.decisionState.decisions, decisions)
        try TestCatalog.rawExecute("DROP TRIGGER test_block_member", at: catalogFile)
        XCTAssertEqual(try dump(Self.untouched + ["cull_collection", "cull_member"]), before, "rien n'a été écrit")

        // Retrait refusé : le membre et la sélection restent.
        model.addSelectedPhoto(toCollection: id)
        model.selectManualCollection(id: id)
        model.selectedPhotoID = try photoID("sans-mot-cle.jpg", in: model)
        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block_remove BEFORE DELETE ON cull_member BEGIN SELECT RAISE(ABORT, 'suppression refusée'); END", at: catalogFile)
        model.removeSelectedPhotoFromActiveCollection()
        XCTAssertNotNil(model.keywordError)
        XCTAssertEqual(model.selectedPhotoID, try photoID("sans-mot-cle.jpg", in: model), "retrait refusé : la sélection ne bouge pas")
        XCTAssertEqual(shown(model), ["sans-mot-cle.jpg"], "la photo reste dans la collection affichée")
        XCTAssertEqual(summary(id, in: model)?.presentCount, 1)
        try TestCatalog.rawExecute("DROP TRIGGER test_block_remove", at: catalogFile)
    }

    // MARK: - Introuvables et dossier inaccessible

    func testAVanishedPhotoBecomesAMissingMemberNamedByItsOldPathAndForgettingItIsNotOfferedWhileItWaitsForARelocation() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        model.selectManualCollection(id: id)
        try FileManager.default.removeItem(at: library.url(paths[1]))
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.photos.count == KeywordFixtures.photoCount - 1 }
        await waitUntil { self.summary(id, in: model)?.missingCount == 1 }

        let collection = try XCTUnwrap(summary(id, in: model))
        XCTAssertEqual(collection.presentCount, 2)
        XCTAssertEqual(collection.missing.map(\.relativePath), [paths[1]], "ancien chemin conservé")
        XCTAssertEqual(shown(model), [paths[0], paths[2]], "la grille ne montre que les présentes")
        XCTAssertEqual(model.displayedPhotoCount, collection.presentCount)
        let notice = try XCTUnwrap(ManualCollectionText.missingNotice(collection.missing))
        XCTAssertTrue(notice.contains(paths[1]))
        XCTAssertTrue(notice.contains("ne rapproche pas"))

        // Slice 008, correction après la livraison 2 (changement VOULU de ce test de la 005) : cette photo disparue
        // porte une appartenance, donc elle est mise à part et attend un rapprochement. « Oublier » ne la retire
        // plus : ce serait perdre la collection qu'un rattachement doit restituer. Le flux d'oubli avec
        // confirmation reste vérifié pour un ancien introuvable (sans départ) par
        // `testTheForgetAndDeletionConfirmationsAreAttached…` et `RelocationLimitsModelTests`.
        XCTAssertEqual(collection.awaitingRelocationCount, 1)
        XCTAssertEqual(collection.forgettableCount, 0)
        let before = try rows("cull_member")
        model.requestForgetMissingMembers()
        XCTAssertNil(model.pendingMissingForgetID, "aucune confirmation d'oubli : l'action est indisponible")
        model.confirmForgetMissingMembers()
        XCTAssertEqual(try rows("cull_member"), before, "rien n'est retiré")
        XCTAssertEqual(summary(id, in: model)?.missingCount, 1)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 2)
        XCTAssertNotNil(ManualCollectionText.awaitingRelocationNotice(awaiting: 1, forgettable: 0), "l'indisponibilité est expliquée")
    }

    /// T028 : la VRAIE fonction de l'option `--vanish` (supprimer, renommer, réécrire en place) puis la vraie
    /// découverte de l'actualisation, sur les fixtures temporaires.
    ///
    /// Slice 008 : ce test décrit un volume **sans identifiant de fichier pris en charge** (aucun rapprochement,
    /// l'identité reste le chemin). Le même scénario sur APFS est dans
    /// `testRenamedPhotoFollowsItsMembershipAndRewrittenPhotoIsSetAsideOnApfs`.
    func testDeletedRenamedAndRewrittenPhotosFollowTheIdentityRulesThroughTheRealDiscovery() async throws {
        fileObserver = NoIdentifierFileObserver()
        let model = await readyModel()
        let id = try XCTUnwrap(createManual("Architecture rangée", in: model))
        let deleted = KeywordFixtures.vanishDeleted, renamedFrom = KeywordFixtures.vanishRenamedFrom
        let rewritten = KeywordFixtures.vanishRewritten, renamedTo = KeywordFixtures.vanishRenamedTo
        for path in [deleted, renamedFrom, rewritten] { try add(path, to: id, in: model) }
        let ids = Dictionary(uniqueKeysWithValues: [deleted, renamedFrom, rewritten].map { ($0, try! photoID($0, in: model)) })
        let before = try dump(["cull_decision"])

        try KeywordFixtures.writeDemoMarker(in: library)
        try KeywordFixtures.vanishForMembership(library)
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.photos.contains { $0.relativePath == renamedTo } }
        await waitUntil { self.summary(id, in: model)?.missingCount == 2 }

        let collection = try XCTUnwrap(summary(id, in: model))
        XCTAssertEqual(collection.presentCount, 1, "seule la photo réécrite en place reste présente")
        XCTAssertEqual(Set(collection.missing.map(\.relativePath)), [deleted, renamedFrom], "supprimée et renommée : introuvables, ancien chemin")
        XCTAssertEqual(try photoID(rewritten, in: model), ids[rewritten], "réécrite en place : même identifiant (limite déclarée)")
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount - 1, "une supprimée, une renommée (même nombre), une réécrite")
        let renamed = try photoID(renamedTo, in: model)
        XCTAssertFalse(ids.values.contains(renamed), "le fichier renommé est une NOUVELLE photo")
        model.selectedPhotoID = renamed
        XCTAssertTrue(model.collectionLists.membershipCollectionIDs.isEmpty, "le fichier renommé n'est dans aucune collection : aucun rapprochement")
        let notice = try XCTUnwrap(ManualCollectionText.missingNotice(collection.missing))
        XCTAssertTrue(notice.contains("ne rapproche pas"))
        XCTAssertEqual(try dump(["cull_decision"]), before, "aucune décision touchée")

        // Un fichier recréé au chemin de la photo supprimée, après une découverte complète : nouvelle photo, hors collection.
        try KeywordFixtures.write(
            KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Autre"]), shade: 0.2), to: deleted, in: library
        )
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.photos.contains { $0.relativePath == deleted } }
        let recreated = try photoID(deleted, in: model)
        XCTAssertNotEqual(recreated, ids[deleted], "identifiant jamais réutilisé")
        model.selectedPhotoID = recreated
        XCTAssertTrue(model.collectionLists.membershipCollectionIDs.isEmpty, "le fichier recréé n'hérite d'aucune appartenance")
        XCTAssertEqual(summary(id, in: model)?.missingCount, 2, "l'ancien membre reste introuvable")
        XCTAssertEqual(summary(id, in: model)?.presentCount, 1)
    }

    /// Le même scénario sur APFS (vrai observateur) : le renommage suit l'appartenance, le fichier supprimé est mis à
    /// part, le fichier réécrit sur place (même identifiant de fichier) reste la même photo (limite déclarée).
    func testRenamedPhotoFollowsItsMembershipAndRewrittenPhotoIsSetAsideOnApfs() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(createManual("Architecture rangée", in: model))
        let deleted = KeywordFixtures.vanishDeleted, renamedFrom = KeywordFixtures.vanishRenamedFrom
        let rewritten = KeywordFixtures.vanishRewritten, renamedTo = KeywordFixtures.vanishRenamedTo
        for path in [deleted, renamedFrom, rewritten] { try add(path, to: id, in: model) }
        let ids = Dictionary(uniqueKeysWithValues: [deleted, renamedFrom, rewritten].map { ($0, try! photoID($0, in: model)) })
        let decisionsBefore = try dump(["cull_decision"])

        try KeywordFixtures.writeDemoMarker(in: library)
        try KeywordFixtures.vanishForMembership(library)
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil && model.photos.contains { $0.relativePath == renamedTo } }
        await waitUntil { self.summary(id, in: model)?.missingCount == 1 }

        let collection = try XCTUnwrap(summary(id, in: model))
        XCTAssertEqual(collection.presentCount, 2, "la photo renommée et la photo réécrite sont présentes")
        XCTAssertEqual(collection.missing.map(\.relativePath), [deleted], "seule la supprimée est introuvable")
        XCTAssertEqual(try photoID(renamedTo, in: model), ids[renamedFrom], "renommée : la même photo, à son nouvel emplacement")
        XCTAssertEqual(try photoID(rewritten, in: model), ids[rewritten], "réécrite sur place : même identifiant de fichier, même photo")
        model.selectedPhotoID = ids[renamedFrom]
        XCTAssertEqual(model.collectionLists.membershipCollectionIDs, [id], "l'appartenance a suivi la photo")
        XCTAssertEqual(try dump(["cull_decision"]), decisionsBefore, "aucune décision touchée")

        let relocation = try XCTUnwrap(model.relocationModel)
        XCTAssertEqual(relocation.relocationNotice, .summary(RelocationSummary(relocated: 1, setAside: 1)))
        XCTAssertEqual(relocation.relocationOverview.entries.map(\.fromPath), [renamedFrom])
        XCTAssertEqual(relocation.relocationOverview.entries.map(\.toPath), [renamedTo])
        XCTAssertEqual(relocation.relocationOverview.setAside.map(\.path), [deleted])

        // Défaire : le fichier renommé redevient une photo sans appartenance ; rien n'est déplacé.
        let snapshot = try library.snapshot()
        let entry = try XCTUnwrap(relocation.relocationOverview.entries.first)
        relocation.requestUndoRelocation(entry.id)
        XCTAssertEqual(relocation.pendingRelocationUndoID, entry.id)
        relocation.confirmUndoRelocation()
        await waitUntil { self.summary(id, in: model)?.missingCount == 2 }
        XCTAssertNil(relocation.relocationUndoRefusal)
        XCTAssertNotEqual(try photoID(renamedTo, in: model), ids[renamedFrom])
        XCTAssertEqual(summary(id, in: model)?.missingCount, 2)
        XCTAssertEqual(try library.snapshot(), snapshot, "défaire ne touche aucun fichier")
    }

    func testAnInaccessibleFolderIsNeverReadAsTheDisappearanceOfItsPhotos() async throws {
        let model = await readyModel()
        let (id, _) = try fillThree(model)
        let moved = library.root.deletingLastPathComponent().appendingPathComponent("moved-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: library.root, to: moved)
        defer { try? FileManager.default.moveItem(at: moved, to: library.root) }
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil }

        XCTAssertEqual(summary(id, in: model)?.missingCount, 0, "dossier introuvable : aucun membre introuvable")
        XCTAssertEqual(summary(id, in: model)?.presentCount, 3, "membres conservés et comptés")
        XCTAssertEqual(try rows("cull_member").count, 3)
        model.selectManualCollection(id: id)
        XCTAssertEqual(model.displayedPhotoCount, 3, "affichés, indisponibles")
    }

    func testAnEmptyCollectionOfOnlyMissingMembersStaysAndSaysSo() async throws {
        let model = await readyModel()
        let id = try XCTUnwrap(createManual("Seule", in: model))
        try add("sans-mot-cle.jpg", to: id, in: model)
        try FileManager.default.removeItem(at: library.url("sans-mot-cle.jpg"))
        model.selectManualCollection(id: id)
        model.refresh()
        await waitUntil { self.summary(id, in: model)?.missingCount == 1 }
        XCTAssertTrue(model.displayedPhotos.isEmpty)
        XCTAssertNotNil(model.activeManualCollection)
        XCTAssertEqual(summary(id, in: model)?.missing.count, 1)
    }

    // MARK: - Persistance et dossier

    func testMembershipsSurviveARelaunchWithoutRereadingAnything() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        model.shutDown()
        models.removeAll { $0 === model }

        let relaunched = makeModel()
        await relaunched.start()?.value
        await waitUntil { relaunched.collectionLists.manualCollections.count == 1 && relaunched.photos.count == KeywordFixtures.photoCount }
        XCTAssertEqual(relaunched.collectionLists.manualCollections.map(\.id), [id])
        XCTAssertEqual(relaunched.collectionLists.manualCollections.first?.presentCount, 3)
        XCTAssertNil(relaunched.viewScope.activeCollectionID, "aucune collection active au relancement")
        relaunched.selectManualCollection(id: id)
        XCTAssertEqual(shown(relaunched), paths)
    }

    func testNothingIsWrittenInThePhotoFolderByAnyMembershipCommand() async throws {
        let model = await readyModel()
        let before = try library.snapshot()
        let (id, paths) = try fillThree(model)
        model.selectManualCollection(id: id)
        model.selectedPhotoID = try photoID(paths[0], in: model)
        model.removeSelectedPhotoFromActiveCollection()
        model.beginRenamingCollection(id: id)
        model.setCollectionDraftName("Renommée")
        model.submitCollectionDraft()
        model.requestCollectionDeletion(id: id)
        model.confirmCollectionDeletion()
        XCTAssertEqual(try library.snapshot(), before)
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.url(".mediahub").path))
    }

    // MARK: - Régressions : collections intelligentes, filtres, avance automatique

    func testSmartCollectionsAndFiltersStayDistinctAndFunctionalNextToManualOnes() async throws {
        let model = await readyModel()
        let (manual, _) = try fillThree(model)
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        model.beginSavingCollection()
        model.setCollectionDraftName("Bâtiments")
        model.submitCollectionDraft()
        let smart = try XCTUnwrap(model.viewScope.activeCollectionID)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertEqual(model.collectionLists.collections.map(\.id), [smart], "la liste intelligente ne contient jamais une manuelle")
        XCTAssertEqual(model.collectionLists.manualCollections.map(\.id), [manual], "la liste manuelle ne contient jamais une intelligente")
        XCTAssertNil(model.activeManualCollection)
        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, 8)

        model.leaveCollection()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        XCTAssertNil(model.viewScope.keywordFilter)
        XCTAssertFalse(model.canSaveCollection)
        model.applyKeywordFilter(pathKey: lieuxArchitecture.pathKey, components: lieuxArchitecture.components)
        XCTAssertTrue(model.canSaveCollection, "un filtre ordinaire peut toujours être enregistré")
        model.clearKeywordFilter()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)

        model.requestCollectionDeletion(id: smart)
        XCTAssertFalse(model.isDeletionPendingForManualCollection)
        model.confirmCollectionDeletion()
        XCTAssertEqual(model.collectionLists.manualCollections.map(\.id), [manual], "supprimer une intelligente ne touche pas les manuelles")
        XCTAssertEqual(model.collectionLists.manualCollections.first?.presentCount, 3)
    }

    func testAutomaticAdvanceAndDecisionsInsideAManualCollectionBehaveAsElsewhere() async throws {
        let model = await readyModel()
        let (id, paths) = try fillThree(model)
        model.setAdvanceAfterDecision(true)
        model.selectManualCollection(id: id)
        model.selectedPhotoID = try photoID(paths[0], in: model)

        model.decide(.keep)
        await waitUntil { model.decisionState.decisions[try! self.photoID(paths[0], in: model)] == .keep }
        XCTAssertEqual(model.selectedPhotoID, try photoID(paths[1], in: model), "l'avance reste dans la collection affichée")
        model.decide(.reject)
        await waitUntil { model.decisionState.decisions[try! self.photoID(paths[1], in: model)] == .reject }
        XCTAssertEqual(model.selectedPhotoID, try photoID(paths[2], in: model))
        XCTAssertEqual(model.decisionState.decisions.count, 2)
        XCTAssertEqual(summary(id, in: model)?.presentCount, 3, "décider ne change aucune appartenance")
    }

    func testWithoutAnActiveCollectionNothingChangesInTheLibraryViewAfterManyCommands() async throws {
        let model = await readyModel()
        try select("sans-mot-cle.jpg", in: model)
        let selected = model.selectedPhotoID
        model.leaveCollection()
        model.clearKeywordFilter()
        XCTAssertEqual(model.selectedPhotoID, selected, "rien à quitter : la sélection est conservée")
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        model.removeSelectedPhotoFromActiveCollection()
        XCTAssertEqual(model.selectedPhotoID, selected)
        XCTAssertNil(model.keywordError)
    }
}
