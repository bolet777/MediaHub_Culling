import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 024 : barre de filtres combinables. Combinaisons et compteurs, retrait des critères, vue conservée par
/// « Tout effacer », sélection masquée, décisions et avance dans la grille filtrée, focus de la recherche,
/// enregistrement et relecture, relancement, anciennes collections. Bibliothèques temporaires uniquement.
@MainActor
final class FilterBarModelTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private let a = "2024/03/a.jpg", b = "2024/03/b.jpg", c = "2024/03/c.jpg", d = "2024/04/d.jpg"
    private let e = "vrac/e.jpg", f = "vrac/f.jpg"
    private let architecture = ["Lieux", "Architecture"]
    private let path = "Lieux/Architecture"

    private func decide(_ path: String, _ action: DecisionAction, expecting: PhotoDecision?) async throws {
        try host.select([path])
        let id = try host.id(path)
        model.decide(action)
        await host.waitUntil { self.model.decisions[id] == expecting }
    }

    private func rate(_ path: String, _ stars: Int) async throws {
        try host.select([path])
        let id = try host.id(path)
        model.rate(PhotoRating(stars))
        await host.waitUntil { self.model.ratings[id]?.value == stars }
    }

    private func tag(_ path: String, _ values: [String]) throws {
        let photo = try host.photo(path)
        let keywords = values.enumerated().map { RawKeyword(container: .image, field: .digiKamTagsList, ord: $0, value: $1) }
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, sidecars: [], keywords: keywords
        ), forPhoto: photo.id), .written)
    }

    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }

    /// a, b conservées ; c à revoir ; d rejetée ; a 5 étoiles, b 3 étoiles, c 5 étoiles.
    private func prepare() async throws {
        try await decide(a, .keep, expecting: .keep)
        try await decide(b, .keep, expecting: .keep)
        try await decide(c, .maybe, expecting: .maybe)
        try await decide(d, .reject, expecting: .reject)
        try await rate(a, 5)
        try await rate(b, 3)
        try await rate(c, 5)
    }

    // MARK: - Combinaisons, compteurs, chips

    func testCombinationsCountersAndRemovableChips() async throws {
        try await prepare()
        XCTAssertEqual(model.libraryPhotoCount, 8)
        XCTAssertTrue(model.filters.isEmpty)
        XCTAssertEqual(model.filterChips, [])
        XCTAssertFalse(model.canSaveCollection, "sans critère, rien à enregistrer")

        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(shown(), [a, b])
        model.toggleDecisionFilter(.maybe)
        XCTAssertEqual(shown(), [a, b, c], "OU entre décisions")
        model.setStarFilter(.atLeast(4))
        XCTAssertEqual(shown(), [a, c], "ET entre catégories")
        XCTAssertEqual(FilterBarText.count(shown: model.displayedPhotoCount, total: model.libraryPhotoCount), FilterBarText.count(shown: 2, total: 8))
        XCTAssertEqual(model.filterChips, [.decision(.keep), .decision(.maybe), .stars])
        XCTAssertTrue(model.canSaveCollection)

        model.removeFilterChip(.decision(.maybe))
        XCTAssertEqual(shown(), [a])
        model.removeFilterChip(.stars)
        XCTAssertEqual(shown(), [a, b])
        model.toggleDecisionFilter(.undecided)
        XCTAssertEqual(shown().count, 2 + 4, "conservées + sans décision (e, f, g, h)")
        model.toggleDecisionFilter(.undecided)
        model.toggleDecisionFilter(.keep)
        XCTAssertTrue(model.filters.isEmpty)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertEqual(try host.decisions().count, 4, "filtrer n'écrit aucune décision")
    }

    func testNameAndFormatCriteriaAndAKeywordCombineWithTheRest() async throws {
        try tag(a, [path]); try tag(b, [path]); try tag(e, [path])
        try await decide(a, .keep, expecting: .keep)
        model.setKeywordCriterion(pathKey: KeywordNormalization.key(of: architecture), components: architecture)
        XCTAssertEqual(shown(), [a, b, e])
        XCTAssertEqual(model.filterChips, [.keyword])
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(shown(), [a], "mot-clé ET décision")
        model.toggleDecisionFilter(.keep)
        model.setFilterSearchText("  B.JPG ")
        XCTAssertEqual(shown(), [b], "nom (casse et espaces de bord ignorés) ET mot-clé")
        XCTAssertEqual(model.filters.name, "B.JPG")
        XCTAssertEqual(model.filterChips, [.keyword, .name])
        model.removeFilterChip(.name)
        XCTAssertEqual(model.filterSearchText, "", "le champ se vide avec la chip")
        XCTAssertEqual(shown(), [a, b, e])
        XCTAssertEqual(model.availableFormats, [.jpeg], "seuls les formats présents sont proposés")
        model.toggleFormatFilter(.png)
        XCTAssertEqual(shown(), [], "aucune de ces photos n'est un PNG")
        model.toggleFormatFilter(.jpeg)
        XCTAssertEqual(shown(), [a, b, e], "formats : OU entre eux")
        XCTAssertEqual(model.filterChips, [.keyword, .format(.jpeg), .format(.png)])
    }

    func testClearAllRemovesTheFiltersButKeepsTheCurrentView() async throws {
        try await prepare()
        model.selectPeriod(.year(2024))
        XCTAssertEqual(model.displayedPhotoCount, 4)
        model.toggleDecisionFilter(.keep)
        model.setFilterSearchText("a")
        XCTAssertEqual(shown(), [a], "les filtres s'appliquent dans la vue courante")
        XCTAssertEqual(model.activePeriod, .year(2024))
        XCTAssertFalse(model.canSaveCollection, "hors bibliothèque entière, la combinaison n'est pas reproductible : pas de bouton")

        model.clearAllFilters()
        XCTAssertTrue(model.filters.isEmpty)
        XCTAssertEqual(model.filterSearchText, "")
        XCTAssertEqual(model.activePeriod, .year(2024), "la vue n'a pas changé")
        XCTAssertEqual(model.displayedPhotoCount, 4)
        XCTAssertEqual(model.libraryPhotoCount, 8)
    }

    // MARK: - Sélection, décisions, avance

    func testAHiddenSelectionIsClearedAndAVisibleOneIsKept() async throws {
        try await decide(a, .keep, expecting: .keep)
        try await decide(b, .keep, expecting: .keep)
        try host.select([a, b, c])
        let ids = [try host.id(a), try host.id(b), try host.id(c)]
        XCTAssertEqual(model.selectionCount, 3)
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(Set(model.selectedPhotoIDs), Set(ids.prefix(2)), "la sélection cachée est retirée, la visible reste")
        model.setFilterSearchText("zzz")
        XCTAssertTrue(model.displayedPhotos.isEmpty)
        XCTAssertNil(model.selectedPhotoID)
        XCTAssertEqual(model.selectionCount, 0)
        model.clearAllFilters()
        XCTAssertNil(model.selectedPhotoID, "retirer les filtres ne ressuscite pas la sélection")
    }

    func testADecisionInTheFilteredGridAdvancesToTheNextShownPhotoAndTheDecidedOneLeavesWhenItNoLongerMatches() async throws {
        model.setAdvanceAfterDecision(true)
        model.toggleDecisionFilter(.undecided)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        try host.select([a])
        let aID = try host.id(a), bID = try host.id(b)
        model.decide(.keep)
        XCTAssertEqual(model.selectedPhotoID, bID, "l'avance se fait dans la grille filtrée, avant que a ne la quitte")
        await host.waitUntil { self.model.decisions[aID] == .keep && !self.shown().contains(self.a) }
        XCTAssertEqual(model.selectedPhotoID, bID)
        XCTAssertEqual(model.displayedPhotoCount, 7)

        model.setAdvanceAfterDecision(false)
        model.decide(.reject)
        await host.waitUntil { self.model.decisions[bID] == .reject && !self.shown().contains(self.b) }
        XCTAssertNil(model.selectedPhotoID, "sans avance, la photo décidée sort et la sélection devient vide")
        XCTAssertEqual(model.displayedPhotoCount, 6)
        XCTAssertEqual(try host.decisions().count, 2)
    }

    // MARK: - Recherche et focus

    func testTypingInTheSearchNeverGivesTheFocusBackToTheGridUntilEnter() async throws {
        let token = model.gridFocusToken
        model.setFilterSearchFocused(true)
        for text in ["a", "a.", "a.j"] {
            model.setFilterSearchText(text)
            XCTAssertEqual(model.gridFocusToken, token, "la frappe ne vole pas le focus")
        }
        XCTAssertEqual(shown(), [a], "la grille suit à chaque frappe")
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(model.gridFocusToken, token, "même un autre critère ne sort pas du champ en cours de saisie")
        model.leaveFilterSearch()
        XCTAssertFalse(model.isFilterSearchFocused)
        XCTAssertNotEqual(model.gridFocusToken, token, "Entrée ou Échap rend le clavier à la grille")
        XCTAssertEqual(model.filters.name, "a.j", "le filtre reste")
    }

    // MARK: - Enregistrement, relecture, relancement

    func testSavingTheCombinationCreatesASmartCollectionThatIsReadBackAfterARelaunch() async throws {
        try await prepare()
        try tag(a, [path]); try tag(b, [path]); try tag(d, [path])
        model.toggleDecisionFilter(.keep)
        model.setStarFilter(.atLeast(4))
        model.setKeywordCriterion(pathKey: KeywordNormalization.key(of: architecture), components: architecture)
        XCTAssertEqual(shown(), [a])
        XCTAssertTrue(model.canSaveCollection)

        model.beginSavingCollection()
        let draft = try XCTUnwrap(model.collectionDraft)
        XCTAssertEqual(draft.name, "", "plusieurs critères : la personne nomme")
        XCTAssertEqual(draft.ruleText, "Décisions : Conserver · Étoiles : Au moins 4 étoiles · Mot-clé : Lieux › Architecture")
        model.setCollectionDraftName("   ")
        model.submitCollectionDraft()
        XCTAssertNotNil(model.collectionDraft, "nom vide : la feuille reste ouverte, rien n'est créé")
        XCTAssertTrue(model.collections.isEmpty)
        model.setCollectionDraftName("Archi à garder")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        let collection = try XCTUnwrap(model.collections.first)
        XCTAssertEqual(collection.collection.name, "Archi à garder")
        XCTAssertEqual(collection.photoCount, 1)
        XCTAssertEqual(model.activeCollectionID, collection.id, "la collection est la vue")
        XCTAssertTrue(model.filters.isEmpty, "la combinaison est devenue la règle : les chips s'effacent")
        XCTAssertEqual(shown(), [a])

        // Son contenu évolue avec les données : une photo qui remplit la règle l'ajoute, sans rien enregistrer.
        try await decide(b, .keep, expecting: .keep)
        try await rate(b, 4)
        await host.waitUntil { self.shown() == [self.a, self.b] }
        await host.waitUntil { self.model.collections.first?.photoCount == 2 }

        // Les filtres de la barre s'ajoutent dans la collection ; « Tout effacer » ne la quitte pas.
        model.setFilterSearchText("b.jpg")
        XCTAssertEqual(shown(), [b])
        model.clearAllFilters()
        XCTAssertEqual(model.activeCollectionID, collection.id)
        XCTAssertEqual(shown(), [a, b])
        XCTAssertFalse(model.canSaveCollection, "une collection affichée n'est pas ré-enregistrée telle quelle")

        // Relancement : même règle, même nombre, mêmes photos.
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        model.shutDown()
        let again = AppModel(
            catalogDirectory: host.support.appendingPathComponent("catalog"),
            cacheDirectory: host.support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: host.preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        await again.start()?.value
        again.select(libraryID: libraryID)
        await host.waitUntil { again.photos.count == SelectionTestHost.paths.count && again.collections.count == 1 }
        XCTAssertTrue(again.filters.isEmpty, "les filtres de la barre ne se restaurent pas")
        let reread = try XCTUnwrap(again.collections.first)
        XCTAssertEqual(reread.collection.rule.displayText, "Décisions : Conserver · Étoiles : Au moins 4 étoiles · Mot-clé : Lieux › Architecture")
        XCTAssertEqual(reread.photoCount, 2)
        again.selectCollection(id: reread.id)
        await host.waitUntil { Set(again.displayedPhotos.map(\.relativePath)) == [self.a, self.b] }
        again.shutDown()
    }

    func testAnOldKeywordCollectionKeepsWorkingAndASavedKeywordAloneStaysTheSameKind() async throws {
        try tag(a, [path]); try tag(b, [path]); try tag(e, ["Portrait"])
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let old = try XCTUnwrap(model.catalog?.createSmartCollection(libraryID: libraryID, name: "Archi", components: architecture))
        await host.waitUntil { self.model.collections.contains { $0.id == old.id } }
        model.selectCollection(id: old.id)
        XCTAssertEqual(shown(), [a, b])
        XCTAssertEqual(model.activeCollectionID, old.id)
        // Un filtre de la barre s'ajoute dans l'ancienne collection ; la règle enregistrée ne bouge pas.
        try await decide(a, .keep, expecting: .keep)
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(shown(), [a])
        model.clearAllFilters()
        XCTAssertEqual(shown(), [a, b])
        XCTAssertEqual(try model.catalog?.collections(inLibrary: libraryID).first?.rule, .keyword(components: architecture))

        // Un mot-clé seul, depuis la barre, s'enregistre comme avant : une règle de la version 1.
        model.leaveCollection()
        XCTAssertNil(model.activeCollectionID)
        model.setKeywordCriterion(pathKey: KeywordNormalization.key(of: ["Portrait"]), components: ["Portrait"])
        XCTAssertEqual(shown(), [e])
        model.beginSavingCollection()
        XCTAssertEqual(model.collectionDraft?.name, "Portrait", "le dernier composant est proposé, comme avant")
        model.submitCollectionDraft()
        let created = try XCTUnwrap(model.catalog?.collections(inLibrary: libraryID).first { $0.name == "Portrait" })
        XCTAssertEqual(created.rule, .keyword(components: ["Portrait"]))
    }

    func testChangingLibraryResetsTheFiltersAndTheirSearchText() async throws {
        await model.add(folder: host.other.root)
        await host.waitUntil { self.model.libraries.count == 2 }
        let first = try XCTUnwrap(model.selectedLibraryID)
        model.toggleDecisionFilter(.keep)
        model.setFilterSearchText("a")
        XCTAssertFalse(model.filters.isEmpty)
        let other = try XCTUnwrap(model.libraries.first { $0.id != first })
        model.select(libraryID: other.id)
        XCTAssertTrue(model.filters.isEmpty)
        XCTAssertEqual(model.filterSearchText, "")
        XCTAssertFalse(model.isFilterSearchFocused)
        model.select(libraryID: first)
        XCTAssertTrue(model.filters.isEmpty, "les filtres ne reviennent pas avec la bibliothèque")
    }

    func testFiltersLeaveCatalogAndFilesUntouched() async throws {
        let before = try host.library.snapshot()
        let decisions = try host.decisions()
        model.toggleDecisionFilter(.reject)
        model.setStarFilter(.review)
        model.setFilterSearchText("a")
        model.toggleFormatFilter(.jpeg)
        model.clearAllFilters()
        XCTAssertEqual(try host.library.snapshot(), before)
        XCTAssertEqual(try host.decisions(), decisions)
        XCTAssertEqual(try host.members(), [])
    }
}
