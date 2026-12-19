import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Filtre par mot-clé vu du modèle réel (slice 003, story 2) : liste, recherche,
/// compteurs, grille filtrée, sélection, décisions, avance, changement de
/// bibliothèque. Les 29 photos de `KeywordFixtures.populate` sont lues par le
/// vrai indexeur ; dossiers, catalogue et préférences sont temporaires.
@MainActor
final class KeywordFilterTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var second: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""

    private static let lieuxArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Lieux", "Architecture"]), components: ["Lieux", "Architecture"]
    )
    private static let architecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Architecture"]), components: ["Architecture"]
    )
    private static let stylesArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Styles", "Architecture"]), components: ["Styles", "Architecture"]
    )

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-keyword-filter-\(UUID().uuidString)")
        preferencesName = "culling-test-filter-preferences-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-keyword-filter")
        second = try TemporaryLibrary(prefix: "culling-keyword-filter-other")
        try KeywordFixtures.populate(library)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Autre"]), shade: 0.3), to: "z1.jpg", in: second)
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.6), to: "z2.jpg", in: second)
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

    private func makeModel(indexer: (@Sendable (Catalog) -> any KeywordIndexing)? = nil) -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: indexer, chooseFolder: { nil }
        )
        models.append(model)
        return model
    }

    /// Modèle sur la première bibliothèque, toutes ses photos affichées et tous
    /// ses mots-clés lus (les trois comptes de référence sont atteints, la lecture est finie).
    private func readyModel() async -> AppModel {
        let model = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount }
        model.openKeywordList()
        await waitUntil {
            model.keywordList.keywords.first { $0.pathKey == Self.lieuxArchitecture.pathKey }?.photoCount == 8
                && model.keywordList.keywords.first { $0.pathKey == Self.architecture.pathKey }?.photoCount == 6
                && model.keywordList.keywords.first { $0.pathKey == Self.stylesArchitecture.pathKey }?.photoCount == 2
                && model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle
        }
        model.closeKeywordList()
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount)
        return model
    }

    private func names(_ photos: [Photo]) -> [String] { photos.map(\.relativePath) }

    private func apply(_ filter: KeywordFilter, in model: AppModel) {
        model.applyKeywordFilter(pathKey: filter.pathKey, components: filter.components)
    }

    private func select(_ name: String, in model: AppModel) throws {
        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == name }).id
    }

    // MARK: - Liste, recherche, compteurs

    func testTheListHasOneRowPerDistinctPathWithCountsThatIncludeDescendants() async {
        let model = await readyModel()
        model.openKeywordList()
        let rows = Dictionary(uniqueKeysWithValues: model.keywordList.keywords.map { ($0.displayText, $0.photoCount) })

        XCTAssertEqual(rows["Architecture"], 6)
        XCTAssertEqual(rows["Lieux › Architecture"], 8)
        XCTAssertEqual(rows["Styles › Architecture"], 2)
        XCTAssertNotNil(rows["Lieux"], "les ancêtres ont leur ligne")
        XCTAssertNotNil(rows["Styles"])
        XCTAssertGreaterThanOrEqual(rows["Lieux"] ?? 0, 8, "le nombre d'un parent inclut ses descendants")
        XCTAssertEqual(model.keywordList.keywords.filter { $0.components.last == "Architecture" }.count, 3,
                       "Architecture et les deux chemins hiérarchiques restent trois mots-clés distincts")
        XCTAssertEqual(model.keywordList.keywords.map(\.displayText).count, Set(model.keywordList.keywords.map(\.pathKey)).count)
    }

    func testTheSearchReducesTheListAndNeverTheGrid() async {
        let model = await readyModel()
        model.openKeywordList()
        let all = model.keywordList.keywords.count

        model.keywordList.setSearchText("arch")
        let found = model.keywordList.visibleKeywords.map(\.displayText)
        XCTAssertTrue(found.contains("Architecture") && found.contains("Lieux › Architecture") && found.contains("Styles › Architecture"))
        XCTAssertLessThan(found.count, all)
        XCTAssertEqual(model.displayedPhotos.count, KeywordFixtures.photoCount, "la recherche ne filtre pas la grille")
        XCTAssertNil(model.viewScope.keywordFilter)

        model.keywordList.setSearchText("zzz-rien")
        XCTAssertEqual(model.keywordList.visibleKeywords, [])
        XCTAssertEqual(model.displayedPhotos.count, KeywordFixtures.photoCount)

        model.keywordList.setSearchText("")
        XCTAssertEqual(model.keywordList.visibleKeywords.count, all)
    }

    func testClosingTheListClearsTheSearchAndTheListIsReadOnlyWhileOpen() async {
        let model = await readyModel()
        model.openKeywordList()
        model.keywordList.setSearchText("arch")
        model.closeKeywordList()
        XCTAssertEqual(model.keywordList.searchText, "")
        XCTAssertEqual(model.keywordList.keywords, [], "la liste n'est lue que tant qu'elle est ouverte")
        model.openKeywordList()
        XCTAssertEqual(model.keywordList.searchText, "")
        XCTAssertFalse(model.keywordList.keywords.isEmpty)
    }

    // MARK: - Filtrer la grille

    func testFilteringShowsExactlyThePhotosOfThePathInGridOrderWithCoherentCounters() async throws {
        let model = await readyModel()
        let expectation = try XCTUnwrap(KeywordFixtures.filterExpectations.first { $0.keyword == ["Lieux", "Architecture"] })
        apply(Self.lieuxArchitecture, in: model)

        XCTAssertEqual(Set(names(model.displayedPhotos)), expectation.photos)
        XCTAssertEqual(names(model.displayedPhotos), names(model.displayedPhotos).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }, "ordre normal de la grille")
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertEqual(model.libraryPhotoCount, KeywordFixtures.photoCount, "N est la bibliothèque entière, filtre ou pas")
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount, "le filtre ne retire rien du catalogue ni de la liste complète")
        XCTAssertEqual(
            KeywordFilterText.bar(Self.lieuxArchitecture, shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: false),
            "Filtre : Lieux › Architecture · 8 photos sur 29"
        )

        // Le nombre de la liste et le nombre de la barre veulent dire la même chose.
        model.openKeywordList()
        XCTAssertEqual(model.keywordList.keywords.first { $0.pathKey == Self.lieuxArchitecture.pathKey }?.photoCount, model.displayedPhotoCount)
    }

    func testArchitectureAndTheHierarchicalPathsFilterDifferentPhotos() async throws {
        let model = await readyModel()
        for expectation in KeywordFixtures.filterExpectations {
            let filter = KeywordFilter(pathKey: KeywordNormalization.key(of: expectation.keyword), components: expectation.keyword)
            apply(filter, in: model)
            XCTAssertEqual(Set(names(model.displayedPhotos)), expectation.photos, expectation.keyword.joined(separator: " › "))
            model.openKeywordList()
            XCTAssertEqual(
                model.keywordList.keywords.first { $0.pathKey == filter.pathKey }?.photoCount, expectation.photos.count,
                "compteur de la liste = photos affichées"
            )
            model.closeKeywordList()
        }
        apply(Self.architecture, in: model)
        XCTAssertFalse(names(model.displayedPhotos).contains("gothique.tiff"), "Architecture seul ne ramène pas Lieux › Architecture seul")
        XCTAssertTrue(names(model.displayedPhotos).contains("archi-racine.jpg"))
        apply(Self.lieuxArchitecture, in: model)
        XCTAssertFalse(names(model.displayedPhotos).contains("archi-racine.jpg"))
    }

    func testAParentPathAlsoShowsThePhotosOfItsDescendants() async throws {
        let model = await readyModel()
        let lieux = KeywordFilter(pathKey: KeywordNormalization.key(of: ["Lieux"]), components: ["Lieux"])
        apply(lieux, in: model)
        let expectation = try XCTUnwrap(KeywordFixtures.filterExpectations.first { $0.keyword == ["Lieux", "Architecture"] })
        XCTAssertTrue(expectation.photos.isSubset(of: Set(names(model.displayedPhotos))))
        model.openKeywordList()
        XCTAssertEqual(model.keywordList.keywords.first { $0.pathKey == lieux.pathKey }?.photoCount, model.displayedPhotoCount)
    }

    func testASecondFilterReplacesTheFirstAndThereIsNeverMoreThanOne() async {
        let model = await readyModel()
        apply(Self.lieuxArchitecture, in: model)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        apply(Self.stylesArchitecture, in: model)
        XCTAssertEqual(model.viewScope.keywordFilter, Self.stylesArchitecture)
        XCTAssertEqual(Set(names(model.displayedPhotos)), ["branche-b.jpg", "architecture-ambigue.jpg"])
    }

    func testChoosingAKeywordClosesTheListAndHandsTheKeyboardBackToTheGrid() async {
        let model = await readyModel()
        model.openKeywordList()
        model.keywordList.setSearchText("arch")
        let token = model.gridFocusToken
        apply(Self.architecture, in: model)
        XCTAssertFalse(model.keywordList.isOpen)
        XCTAssertEqual(model.keywordList.searchText, "")
        XCTAssertGreaterThan(model.gridFocusToken, token)
    }

    // MARK: - Retrait du filtre

    func testRemovingTheFilterRestoresTheWholeLibraryAndKeepsAVisibleSelection() async throws {
        let model = await readyModel()
        apply(Self.lieuxArchitecture, in: model)
        try select("gothique.tiff", in: model)
        let selected = model.selectedPhotoID
        let token = model.gridFocusToken

        model.clearKeywordFilter()

        XCTAssertNil(model.viewScope.keywordFilter)
        XCTAssertEqual(model.displayedPhotos, model.photos)
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
        XCTAssertEqual(model.selectedPhotoID, selected, "la photo reste visible : la sélection est conservée")
        XCTAssertGreaterThan(model.gridFocusToken, token, "le clavier revient à la grille")
    }

    // MARK: - Sélection et aperçu

    func testASelectionOutsideTheFilteredGridIsClearedAndNeverMovesToAnotherPhoto() async throws {
        let model = await readyModel()
        try select("sans-mot-cle.jpg", in: model)
        XCTAssertNotNil(model.selectedPhoto)

        apply(Self.lieuxArchitecture, in: model)

        XCTAssertNil(model.selectedPhotoID, "sa photo n'est pas dans la grille filtrée")
        XCTAssertNil(model.selectedPhoto, "l'aperçu n'a rien à montrer")
        XCTAssertEqual(model.selectedKeywordInfo.state, .pending)
        // Retirer le filtre ne ressuscite pas l'ancienne sélection.
        model.clearKeywordFilter()
        XCTAssertNil(model.selectedPhotoID)
    }

    func testASelectionInsideTheFilteredGridSurvivesAndKeepsItsKeywords() async throws {
        let model = await readyModel()
        try select("branche-a.jpg", in: model)
        let id = model.selectedPhotoID
        apply(Self.lieuxArchitecture, in: model)
        XCTAssertEqual(model.selectedPhotoID, id)
        await waitUntil { model.selectedKeywordInfo.keywords.contains { $0.displayText == "Lieux › Architecture" } }
        XCTAssertTrue(model.selectedKeywordInfo.keywords.contains { $0.displayText == "Lieux › Architecture" })
        XCTAssertTrue(model.displayedPhotos.contains { $0.id == id })
    }

    func testClickingAKeywordOfThePanelFiltersOnThatPath() async throws {
        let model = await readyModel()
        try select("branche-a.jpg", in: model)
        await waitUntil { !model.selectedKeywordInfo.keywords.isEmpty }
        let keyword = try XCTUnwrap(model.selectedKeywordInfo.keywords.first { $0.displayText == "Lieux › Architecture" })
        model.applyKeywordFilter(pathKey: keyword.pathKey, components: keyword.components)
        XCTAssertEqual(model.viewScope.keywordFilter, Self.lieuxArchitecture)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertNotNil(model.selectedPhotoID, "la photo du bloc porte ce mot-clé : elle reste sélectionnée")
    }

    func testAPhotoWithOnlyADescendantKeywordStaysInTheAncestorFilter() async throws {
        // gothique.tiff ne porte que « Lieux › Architecture › Gothique » : l'ancêtre le ramène.
        let model = await readyModel()
        apply(Self.lieuxArchitecture, in: model)
        XCTAssertTrue(names(model.displayedPhotos).contains("gothique.tiff"))
        try select("gothique.tiff", in: model)
        await waitUntil { !model.selectedKeywordInfo.keywords.isEmpty }
        XCTAssertEqual(model.selectedKeywordInfo.keywords.map(\.displayText), ["Lieux › Architecture › Gothique"])
        XCTAssertEqual(model.selectedPhotoID, model.photos.first { $0.relativePath == "gothique.tiff" }?.id)
    }

    // MARK: - Sans résultat

    func testAFilterWithoutResultStaysActiveAndRemovable() async throws {
        let model = await readyModel()
        try select("gothique.tiff", in: model)
        let nothing = KeywordFilter(pathKey: KeywordNormalization.key(of: ["Disparu"]), components: ["Disparu"])
        apply(nothing, in: model)

        XCTAssertEqual(model.viewScope.keywordFilter, nothing, "le filtre n'est pas retiré seul")
        XCTAssertEqual(model.displayedPhotos, [])
        XCTAssertEqual(model.displayedPhotoCount, 0)
        XCTAssertEqual(model.libraryPhotoCount, KeywordFixtures.photoCount)
        XCTAssertNil(model.selectedPhotoID)
        XCTAssertEqual(
            KeywordFilterText.bar(nothing, shown: 0, total: 29, partial: false),
            "Filtre : Disparu · 0 photo sur 29"
        )
        XCTAssertEqual(KeywordFilterText.noResult, "Aucune photo ne porte plus ce mot-clé.")

        model.clearKeywordFilter()
        XCTAssertNil(model.viewScope.keywordFilter)
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
    }

    // MARK: - Changement de bibliothèque

    func testChangingLibraryRemovesTheFilterAndItIsNotKeptWhenComingBack() async throws {
        let model = await readyModel()
        let firstID = try XCTUnwrap(model.selectedLibraryID)
        apply(Self.lieuxArchitecture, in: model)
        model.openKeywordList()
        model.keywordList.setSearchText("arch")

        await model.add(folder: second.root)
        await waitUntil { model.photos.count == 2 && model.selectedLibraryID != firstID }
        XCTAssertNil(model.viewScope.keywordFilter, "le filtre ne passe pas à l'autre bibliothèque")
        XCTAssertFalse(model.keywordList.isOpen)
        XCTAssertEqual(model.keywordList.searchText, "")
        XCTAssertEqual(names(model.displayedPhotos), ["z1.jpg", "z2.jpg"])
        XCTAssertEqual(model.keywordReadLimits, KeywordReadLimits(), "les limites sont celles de la nouvelle bibliothèque")

        model.select(libraryID: firstID)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount }
        XCTAssertNil(model.viewScope.keywordFilter, "il n'est pas conservé au retour")
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
    }

    func testTheListOfTheNewLibraryIsNeverTheOldOne() async throws {
        let model = await readyModel()
        model.openKeywordList()
        XCTAssertTrue(model.keywordList.keywords.contains { $0.displayText == "Lieux › Architecture" })
        await model.add(folder: second.root)
        await waitUntil { model.photos.count == 2 }
        model.openKeywordList()
        await waitUntil { model.keywordList.keywords.map(\.displayText) == ["Autre"] && model.libraryRun.keywordIndexing == .idle }
        XCTAssertEqual(model.keywordList.keywords.map(\.displayText), ["Autre"])
        XCTAssertEqual(model.keywordList.keywords.first?.photoCount, 1)
    }

    // MARK: - Résultats potentiellement incomplets

    func testTheIncompleteLimitIsKnownForTheLibraryAndOnlyThenAddedToTheBar() async throws {
        let model = await readyModel()
        await waitUntil { model.keywordReadLimits.isPotentiallyIncomplete }
        XCTAssertEqual(model.keywordReadLimits, KeywordReadLimits(photosWithIPTCNotRead: 1), "xmp-et-iptc.jpg, seule image avec XMP et IPTC")

        apply(Self.architecture, in: model)
        XCTAssertEqual(model.displayedPhotoCount, 6)
        XCTAssertEqual(
            KeywordFilterText.incomplete(model.keywordReadLimits),
            "Résultat potentiellement incomplet : les mots-clés IPTC de 1 photo ne sont pas lus.",
            "N est celui de la bibliothèque (1), pas celui des photos affichées (6)"
        )
        XCTAssertNotEqual(model.displayedPhotoCount, model.keywordReadLimits.photosWithIPTCNotRead)
        XCTAssertNotNil(KeywordFilterText.incompleteForList(model.keywordReadLimits))
        XCTAssertNil(KeywordFilterText.incomplete(KeywordReadLimits()), "sans limite connue : rien n'est ajouté")
        XCTAssertNil(KeywordFilterText.incompleteForList(KeywordReadLimits()))
    }

    func testAPartialResultIsSaidWhileReadingAndSeparatelyFromTheIncompleteLimit() async throws {
        let gate = Gate()
        let model = makeModel(indexer: { _ in GatedKeywordIndexer(gate: gate) })
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount && model.libraryRun.keywordIndexing != .idle }
        XCTAssertNotEqual(model.libraryRun.keywordIndexing, .idle)

        apply(Self.architecture, in: model)
        XCTAssertTrue(model.isFilterResultPartial)
        let bar = KeywordFilterText.bar(Self.architecture, shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: model.isFilterResultPartial)
        XCTAssertTrue(bar.hasSuffix(" · résultat partiel, lecture en cours"), bar)
        XCTAssertNil(KeywordFilterText.incomplete(model.keywordReadLimits), "la limite IPTC est une autre mention")

        await gate.open()
        await waitUntil { model.libraryRun.keywordIndexing == .idle }
        XCTAssertFalse(model.isFilterResultPartial)
        XCTAssertFalse(KeywordFilterText.bar(Self.architecture, shown: 0, total: 29, partial: model.isFilterResultPartial).contains("partiel"))
    }

    func testTheFilterFollowsTheReadingWhileItAdvances() async throws {
        // Filtre posé AVANT la fin de la lecture : la grille se complète d'elle-même.
        let model = makeModel()
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount }
        apply(Self.lieuxArchitecture, in: model)
        XCTAssertLessThanOrEqual(model.displayedPhotoCount, 8)
        await waitUntil { model.displayedPhotoCount == 8 }
        XCTAssertEqual(model.displayedPhotoCount, 8)
    }

    // MARK: - Décisions et avance dans la grille filtrée

    func testDecisionsStayOnTheRightPhotosAndNeverRemoveOneFromTheFilteredGrid() async throws {
        let model = await readyModel()
        apply(Self.lieuxArchitecture, in: model)
        let displayed = model.displayedPhotos
        let target = displayed[2]
        model.selectedPhotoID = target.id

        model.decide(.keep)
        await waitUntil { model.decisionState.decisions[target.id] == .keep }
        XCTAssertEqual(model.decisionState.decisions, [target.id: .keep], "une seule décision, sur la photo sélectionnée")
        XCTAssertEqual(model.displayedPhotos, displayed, "la décision ne retire aucune photo")
        XCTAssertEqual(model.selectedPhotoID, target.id, "sans avance, la sélection reste en place")

        // Le filtre ne tient pas compte des décisions : retirer puis remettre le filtre.
        model.clearKeywordFilter()
        XCTAssertEqual(model.decisionState.decisions[target.id], .keep)
        apply(Self.lieuxArchitecture, in: model)
        XCTAssertEqual(model.displayedPhotos, displayed)
    }

    func testAdvanceFollowsTheDisplayedPhotosOnly() async throws {
        let model = await readyModel()
        model.setAdvanceAfterDecision(true)
        apply(Self.lieuxArchitecture, in: model)
        let displayed = model.displayedPhotos
        XCTAssertGreaterThan(displayed.count, 2)

        // Les photos suivantes de la bibliothèque ne sont pas celles de la grille.
        let first = displayed[0]
        let libraryNext = try XCTUnwrap(model.photos.firstIndex { $0.id == first.id }.map { model.photos[$0 + 1] })
        XCTAssertNotEqual(libraryNext.id, displayed[1].id, "il y a bien des photos masquées entre deux affichées")

        model.selectedPhotoID = first.id
        model.decide(.keep)
        await waitUntil { model.selectedPhotoID == displayed[1].id }
        XCTAssertEqual(model.selectedPhotoID, displayed[1].id, "la photo suivante affichée, jamais une photo masquée")
        await waitUntil { model.decisionState.decisions[first.id] == .keep }
        XCTAssertEqual(model.decisionState.decisions[first.id], .keep)

        model.decide(.reject)
        await waitUntil { model.selectedPhotoID == displayed[2].id }
        XCTAssertEqual(model.selectedPhotoID, displayed[2].id)
        await waitUntil { model.decisionState.decisions[displayed[1].id] == .reject }
        XCTAssertEqual(model.decisionState.decisions[displayed[1].id], .reject)
    }

    func testAtTheEndOfTheFilteredGridTheDecisionIsSavedAndTheSelectionStays() async throws {
        let model = await readyModel()
        model.setAdvanceAfterDecision(true)
        apply(Self.stylesArchitecture, in: model)
        let last = try XCTUnwrap(model.displayedPhotos.last)
        XCTAssertLessThan(model.photos.firstIndex { $0.id == last.id }! + 1, model.photos.count + 1)
        model.selectedPhotoID = last.id

        model.decide(.maybe)
        await waitUntil { model.decisionState.decisions[last.id] == .maybe }
        XCTAssertEqual(model.decisionState.decisions[last.id], .maybe)
        XCTAssertEqual(model.selectedPhotoID, last.id, "dernière photo affichée : la sélection reste, rien d'autre n'est choisi")
    }

    func testTwentyChainedDecisionsEachLandOnTheRightPhotoOfTheDisplayedGrid() async throws {
        let model = await readyModel()
        model.setAdvanceAfterDecision(true)
        apply(Self.lieuxArchitecture, in: model)
        let displayed = model.displayedPhotos.map(\.id)
        let hidden = Set(model.photos.map(\.id)).subtracting(displayed)
        model.selectedPhotoID = displayed[0]
        let actions: [DecisionAction] = [.keep, .maybe, .reject]

        var expected: [Int64: PhotoDecision] = [:]
        var position = 0
        for step in 0..<20 {
            let action = actions[step % actions.count]
            XCTAssertEqual(model.selectedPhotoID, displayed[position], "décision \(step + 1)")
            model.decide(action)
            expected[displayed[position]] = action.decision
            if position < displayed.count - 1 {
                position += 1
                await waitUntil { model.selectedPhotoID == displayed[position] }
            }
            await waitUntil { model.decisionState.decisions == expected }
            XCTAssertEqual(model.decisionState.decisions, expected, "décision \(step + 1)")
        }
        XCTAssertEqual(model.selectedPhotoID, displayed.last, "la sélection reste sur la dernière photo affichée")
        XCTAssertTrue(hidden.allSatisfy { model.decisionState.decisions[$0] == nil }, "aucune photo masquée n'a reçu de décision")
        XCTAssertEqual(model.displayedPhotos.map(\.id), displayed, "les décisions ne retirent rien de la grille filtrée")
    }

    func testWhileReadingTheGridIsAlreadyThereAndDecisionsAreNeitherDelayedNorModified() async throws {
        let gate = Gate()
        let model = makeModel(indexer: { _ in GatedKeywordIndexer(gate: gate) })
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount && model.libraryRun.keywordIndexing != .idle }
        XCTAssertNotEqual(model.libraryRun.keywordIndexing, .idle, "la lecture est en cours")
        XCTAssertEqual(model.displayedPhotos.count, KeywordFixtures.photoCount, "la grille n'a pas attendu la lecture")

        let photo = model.displayedPhotos[3]
        model.selectedPhotoID = photo.id
        model.decide(.reject)
        await waitUntil { model.decisionState.decisions[photo.id] == .reject }
        XCTAssertEqual(model.decisionState.decisions[photo.id], .reject, "décision enregistrée pendant la lecture, sans attendre")
        XCTAssertNotEqual(model.libraryRun.keywordIndexing, .idle, "...et la lecture n'a pas fini pour autant")

        // Filtre posé pendant la lecture : la sélection et la décision déjà prises ne bougent pas.
        apply(Self.architecture, in: model)
        XCTAssertTrue(model.isFilterResultPartial)
        await gate.open()
        await waitUntil { model.libraryRun.keywordIndexing == .idle }
        XCTAssertEqual(model.decisionState.decisions[photo.id], .reject, "la fin de la lecture ne touche pas aux décisions")
        // Le changement de bibliothèque arrête la lecture : testLeavingALibraryStopsItsReading (KeywordPanelTests).
    }

    // MARK: - Focus

    func testTheKeyboardIsNotTakenFromTheSearchFieldWhileTheListIsOpen() async {
        let model = await readyModel()
        var token = model.gridFocusToken
        model.openKeywordList()
        XCTAssertGreaterThan(model.gridFocusToken, token, "ouvrir la liste rend le clavier à la grille (contrat)")

        token = model.gridFocusToken
        model.requestGridFocus()
        XCTAssertEqual(model.gridFocusToken, token, "retour dans la fenêtre pendant la saisie : le champ garde le focus")

        model.closeKeywordList()
        XCTAssertGreaterThan(model.gridFocusToken, token, "fermer la liste rend le clavier à la grille")
        token = model.gridFocusToken
        model.requestGridFocus()
        XCTAssertGreaterThan(model.gridFocusToken, token, "liste fermée : comportement de la slice 002")
    }

    // MARK: - Textes

    func testLabelsAreExplicitAndPluralised() {
        XCTAssertEqual(
            KeywordFilterText.rowLabel(LibraryKeyword(pathKey: "k", components: ["Lieux", "Architecture"], photoCount: 3)),
            "Mot-clé Lieux › Architecture, 3 photos"
        )
        XCTAssertEqual(
            KeywordFilterText.rowLabel(LibraryKeyword(pathKey: "k", components: ["Paris"], photoCount: 1)),
            "Mot-clé Paris, 1 photo"
        )
        XCTAssertEqual(
            KeywordFilterText.panelRowLabel(PhotoKeyword(pathKey: "k", components: ["Lieux", "Architecture"], sources: .image)),
            "Mot-clé : Lieux › Architecture, provenance image"
        )
        XCTAssertEqual(
            KeywordFilterText.bar(Self.architecture, shown: 1, total: 1_234, partial: false),
            "Filtre : Architecture · 1 photo sur 1\u{202F}234"
        )
        XCTAssertEqual(KeywordFilterText.announcement(nil, shown: 29, total: 29), "Filtre retiré. 29 photos.")
        XCTAssertEqual(KeywordFilterText.announcement(Self.architecture, shown: 6, total: 29), "Filtre : Architecture. 6 photos sur 29.")
    }

    func testListMessagesSayWhatTheNumbersMeanAndWhetherReadingIsOngoing() {
        XCTAssertEqual(
            KeywordFilterText.listProgress(indexing: .running(done: 12, total: 29), discovery: .idle),
            "Lecture des mots-clés : 12 sur 29 · nombres partiels"
        )
        XCTAssertNil(KeywordFilterText.listProgress(indexing: .idle, discovery: .idle))
        XCTAssertEqual(KeywordFilterText.emptyList(searching: nil, reading: false), "Aucun mot-clé trouvé dans cette bibliothèque")
        XCTAssertEqual(KeywordFilterText.emptyList(searching: nil, reading: true), "Lecture en cours…")
        XCTAssertEqual(KeywordFilterText.emptyList(searching: "xyz", reading: false), "Aucun mot-clé ne contient « xyz ».")
        XCTAssertTrue(KeywordFilterText.countMeaning.contains("sous-mots-clés"))
    }
}

// MARK: - Indexeur scripté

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

/// Indexeur qui reste « en cours » tant que le test ne rouvre pas la porte.
private struct GatedKeywordIndexer: KeywordIndexing {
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
