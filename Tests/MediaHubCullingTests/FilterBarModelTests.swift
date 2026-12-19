import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SQLite3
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
        await host.waitUntil { self.model.decisionState.decisions[id] == expecting }
    }

    private func rate(_ path: String, _ stars: Int) async throws {
        try host.select([path])
        let id = try host.id(path)
        model.rate(PhotoRating(stars))
        // Slice 089 : l'étoile est visible au retour du clic ; la décision suit par son observation.
        let decision = try model.catalog?.decision(forPhoto: id)
        await host.waitUntil { self.model.notes.ratings[id]?.value == stars && self.model.decisionState.decisions[id] == decision }
        XCTAssertEqual(model.selectedPhotoID, id, "noter n'avance pas")
    }

    private func tag(_ path: String, _ values: [String]) throws {
        let photo = try host.photo(path)
        let keywords = values.enumerated().map { RawKeyword(field: .digiKamTagsList, ord: $0, value: $1) }
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: keywords
        ), forPhoto: photo.id), .written)
    }

    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }

    /// a, b conservées ; c passe d'À revoir à Conservée avec ses étoiles ; d rejetée.
    /// Notes : a 5 étoiles, b 3 étoiles, c 5 étoiles.
    private func prepare() async throws {
        try await decide(a, .keep, expecting: .keep)
        try await decide(b, .keep, expecting: .keep)
        try await decide(c, .maybe, expecting: .maybe)
        try await decide(d, .reject, expecting: .reject)
        try await rate(a, 5)
        try await rate(b, 3)
        try await rate(c, 5)
        XCTAssertEqual(model.decisionState.decisions[try host.id(c)], .keep, "étoiler une photo À revoir la conserve")
    }

    // MARK: - Combinaisons, compteurs, chips

    func testCombinationsCountersAndRemovableChips() async throws {
        try await prepare()
        XCTAssertEqual(model.libraryPhotoCount, 8)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.filterChips, [])
        XCTAssertFalse(model.canSaveCollection, "sans critère, rien à enregistrer")

        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(shown(), [a, b, c])
        model.toggleDecisionFilter(.maybe)
        XCTAssertEqual(shown(), [a, b, c], "c n'est plus À revoir après sa notation")
        model.setStarFilter(.atLeast(4))
        XCTAssertEqual(shown(), [a, c], "ET entre catégories")
        XCTAssertEqual(FilterBarText.count(shown: model.displayedPhotoCount, total: model.libraryPhotoCount), FilterBarText.count(shown: 2, total: 8))
        XCTAssertEqual(model.filterChips, [.decision(.keep), .decision(.maybe), .stars])
        XCTAssertTrue(model.canSaveCollection)

        model.removeFilterChip(.decision(.maybe))
        XCTAssertEqual(shown(), [a, c])
        model.removeFilterChip(.stars)
        XCTAssertEqual(shown(), [a, b, c])
        model.toggleDecisionFilter(.undecided)
        XCTAssertEqual(shown().count, 3 + 4, "conservées + sans décision (e, f, g, h)")
        model.toggleDecisionFilter(.undecided)
        model.toggleDecisionFilter(.keep)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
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
        XCTAssertEqual(model.filterBar.filters.name, "B.JPG")
        XCTAssertEqual(model.filterChips, [.keyword, .name])
        model.removeFilterChip(.name)
        XCTAssertEqual(model.filterBar.filterSearchText, "", "le champ se vide avec la chip")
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
        XCTAssertEqual(model.viewScope.activePeriod, .year(2024))
        XCTAssertFalse(model.canSaveCollection, "hors bibliothèque entière, la combinaison n'est pas reproductible : pas de bouton")

        model.clearAllFilters()
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.filterBar.filterSearchText, "")
        XCTAssertEqual(model.viewScope.activePeriod, .year(2024), "la vue n'a pas changé")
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
        await host.waitUntil { self.model.decisionState.decisions[aID] == .keep && !self.shown().contains(self.a) }
        XCTAssertEqual(model.selectedPhotoID, bID)
        XCTAssertEqual(model.displayedPhotoCount, 7)

        model.setAdvanceAfterDecision(false)
        model.decide(.reject)
        await host.waitUntil { self.model.decisionState.decisions[bID] == .reject && !self.shown().contains(self.b) }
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
        XCTAssertFalse(model.filterBar.isFilterSearchFocused)
        XCTAssertNotEqual(model.gridFocusToken, token, "Entrée ou Échap rend le clavier à la grille")
        XCTAssertEqual(model.filterBar.filters.name, "a.j", "le filtre reste")
    }

    /// Slice 026 : la recherche ne fait pas partie du brouillon. Elle écrit `filters.name` à chaque frappe, sans
    /// session ni brouillon ; Entrée ou Échap gardent le texte.
    func testSearchWritesTheNameAtOnceAndEnterOrEscapeKeepItWithoutAnyDraft() async throws {
        XCTAssertEqual(model.filterPanel.phase, .absent)
        model.setFilterSearchFocused(true)
        for (text, expected) in [("b", "b"), ("b.j", "b.j"), ("  B.JPG ", "B.JPG")] {
            model.setFilterSearchText(text)
            XCTAssertEqual(model.filterBar.filters.name, expected, "le nom est écrit tout de suite, normalisé")
            XCTAssertEqual(model.filterPanel.phase, .absent)
            XCTAssertNil(model.filterPanel.draft, "aucun brouillon n'existe pour la recherche")
        }
        XCTAssertEqual(shown(), [b])
        XCTAssertEqual(model.filterChips, [.name])

        model.leaveFilterSearch()
        XCTAssertEqual(model.filterBar.filters.name, "B.JPG", "Entrée ou Échap gardent le texte")
        XCTAssertEqual(model.filterBar.filterSearchText, "  B.JPG ")
        XCTAssertFalse(model.filterBar.isFilterSearchFocused)
        XCTAssertEqual(shown(), [b])
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertNil(model.filterPanel.draft)

        model.setFilterSearchText("")
        XCTAssertEqual(model.filterBar.filters.name, "", "effacer le champ retire le critère tout de suite")
        XCTAssertEqual(model.displayedPhotoCount, 8)
    }

    // MARK: - Panneau « Filtres » (slice 026)

    /// Le brouillon ne change ni `filters`, ni la grille, ni les pastilles. « Appliquer » écrit les quatre champs, garde
    /// le nom de la recherche et termine la session.
    func testTheDraftChangesNothingUntilApplyAndApplyKeepsTheSearchName() async throws {
        try await prepare()
        model.setFilterSearchText("jpg")
        XCTAssertEqual(model.filterBar.filters.name, "jpg")
        XCTAssertEqual(model.displayedPhotoCount, 8)

        model.openFilterPanel()
        XCTAssertTrue(model.isFilterPanelOpen)
        model.toggleDraftDecision(.keep)
        model.setDraftStars(.atLeast(4))
        model.toggleDraftFormat(.jpeg)
        XCTAssertEqual(model.filterPanel.draft?.decisions, [.keep])
        XCTAssertTrue(model.filterBar.filters.decisions.isEmpty, "le brouillon n'est pas publié")
        XCTAssertNil(model.filterBar.filters.stars)
        XCTAssertEqual(model.displayedPhotoCount, 8, "la grille ne bouge pas")
        XCTAssertEqual(model.filterChips, [.name], "aucune pastille pour le brouillon")
        XCTAssertEqual(model.appliedFilterCount, 1, "le badge compte les conditions appliquées")

        XCTAssertTrue(model.applyFilterDraft())
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep])
        XCTAssertEqual(model.filterBar.filters.stars, .atLeast(4))
        XCTAssertEqual(model.filterBar.filters.formats, [.jpeg])
        XCTAssertEqual(model.filterBar.filters.name, "jpg", "Appliquer conserve le nom saisi")
        XCTAssertEqual(shown(), [a, c])
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertFalse(model.isFilterPanelOpen)
        XCTAssertEqual(model.appliedFilterCount, 4)
        XCTAssertFalse(model.applyFilterDraft(), "sans session, il n'y a plus rien à appliquer")
    }

    func testAbandoningLeavesEverythingAndReopeningShowsTheAppliedValues() async throws {
        try await prepare()
        model.toggleDecisionFilter(.keep)
        model.openFilterPanel()
        model.toggleDraftDecision(.reject)
        model.setDraftStars(.review)
        model.abandonFilterDraft()
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep])
        XCTAssertNil(model.filterBar.filters.stars)
        XCTAssertEqual(shown(), [a, b, c])
        model.openFilterPanel()
        XCTAssertEqual(model.filterPanel.draft?.decisions, [.keep], "le brouillon rouvert est une copie des critères appliqués")
        XCTAssertNil(model.filterPanel.draft?.stars)
        model.toggleFilterPanel()
        XCTAssertEqual(model.filterPanel.phase, .absent, "un second clic sur Filtres abandonne")
    }

    /// Retirer une pastille, tout effacer et saisir dans la recherche écrivent leur effet tout de suite et terminent la
    /// session : un « Appliquer » ne ressuscite pas l'ancien brouillon.
    func testChipClearAllAndSearchEndTheSessionAfterWritingTheirEffect() async throws {
        try await prepare()
        model.selectPeriod(.year(2024))
        model.toggleDecisionFilter(.keep)
        model.setStarFilter(.atLeast(4))
        model.setFilterSearchText("a")

        // Une pastille.
        model.openFilterPanel()
        model.toggleDraftDecision(.maybe)
        model.removeFilterChip(.stars)
        XCTAssertNil(model.filterBar.filters.stars, "l'effet de la pastille est écrit")
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep], "le brouillon n'est pas appliqué par ce geste")
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertFalse(model.applyFilterDraft(), "l'ancien brouillon n'existe plus")
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep])

        // Tout effacer : la vue reste.
        model.openFilterPanel()
        model.setDraftStars(.atLeast(1))
        model.clearAllFilters()
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertNil(model.filterPanel.draft)
        XCTAssertEqual(model.viewScope.activePeriod, .year(2024), "Tout effacer ne quitte pas la période")
        XCTAssertFalse(model.applyFilterDraft())
        XCTAssertTrue(model.filterBar.filters.isEmpty)

        // La recherche : le nom saisi reste, la session prend fin, les autres champs ne bougent pas.
        model.toggleDecisionFilter(.keep)
        model.openFilterPanel()
        model.toggleDraftDecision(.reject)
        model.setFilterSearchText("b")
        XCTAssertEqual(model.filterBar.filters.name, "b")
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep])
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertFalse(model.keywordList.isOpen)

        // Mettre le focus dans la recherche termine aussi la session.
        model.openFilterPanel()
        model.setFilterSearchFocused(true)
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertEqual(model.filterBar.filters.name, "b")
    }

    /// Régression trouvée à l'essai : le champ de recherche réécrit parfois **le même texte** (focus pris ou perdu).
    /// Ce n'est pas une saisie : la session du panneau, ouverte ou tenue, ne doit pas se terminer. De même, le focus
    /// que le système rend au champ pendant qu'une surface se ferme ne termine pas une session tenue.
    func testRewritingTheSameSearchTextOrFocusingDuringAHoldDoesNotEndTheSession() async throws {
        model.setFilterSearchText("b")
        model.openFilterPanel()
        model.toggleDraftDecision(.keep)
        model.setFilterSearchText("b")
        XCTAssertEqual(model.filterPanel.phase, .open, "le même texte n'est pas une saisie")
        XCTAssertEqual(model.filterPanel.draft?.decisions, [.keep])

        model.toggleDecisionFilter(.undecided)
        model.requestSavingSmartCollection()
        XCTAssertTrue(model.isFilterSavePromptPresented)
        model.setFilterSearchFocused(true)
        XCTAssertEqual(model.filterPanel.phase, .held, "une session tenue ne se termine pas pour un focus du système")
        XCTAssertTrue(model.isFilterSavePromptPresented)
        model.setFilterSearchFocused(false)
        model.resolveFilterSavePrompt(.cancel)
        XCTAssertEqual(model.filterPanel.phase, .open)

        model.setFilterSearchText("bc")
        XCTAssertEqual(model.filterPanel.phase, .absent, "une vraie saisie termine la session")
    }

    /// Le mot-clé du brouillon n'est résolu qu'à « Appliquer ». Un échec n'écrit rien : le panneau reste ouvert avec son
    /// brouillon et l'erreur non modale.
    func testAKeywordDraftIsResolvedAtApplyAndAFailureWritesNothing() async throws {
        try tag(a, [path]); try tag(b, [path])
        try await decide(a, .keep, expecting: .keep)
        model.openFilterPanel()
        model.setDraftKeyword(architecture)
        model.toggleDraftDecision(.keep)
        XCTAssertNil(model.filterBar.filters.keyword)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertTrue(model.applyFilterDraft())
        XCTAssertEqual(model.filterBar.filters.keyword, architecture)
        XCTAssertEqual(shown(), [a])
        model.clearAllFilters()

        try breakKeywordTable()
        model.openFilterPanel()
        model.setDraftKeyword(architecture)
        model.toggleDraftDecision(.keep)
        XCTAssertFalse(model.applyFilterDraft())
        XCTAssertTrue(model.filterBar.filters.isEmpty, "aucun des quatre champs n'est écrit")
        XCTAssertEqual(model.displayedPhotoCount, 8)
        XCTAssertEqual(model.filterPanel.phase, .open, "le panneau reste ouvert")
        XCTAssertEqual(model.filterPanel.draft?.keyword, architecture, "avec son brouillon")
        XCTAssertEqual(model.filterPanel.draft?.decisions, [.keep])
        XCTAssertNotNil(model.keywordError, "l'erreur non modale est posée")
    }

    /// Une seule surface à la fois, le bouton d'enregistrement lit les critères **appliqués**, et chaque issue du
    /// dialogue laisse la session dans l'état prévu.
    func testSavingFromThePanelShowsOneSurfaceAtATimeAndReadsTheAppliedCriteria() async throws {
        try await prepare()

        // Rien d'appliqué : pas d'enregistrement, même si le brouillon est riche.
        model.openFilterPanel()
        model.toggleDraftDecision(.keep)
        XCTAssertFalse(model.canSaveCollection, "lu sur les critères appliqués, jamais sur le brouillon")
        model.requestSavingSmartCollection()
        XCTAssertNil(model.collectionDraft)
        XCTAssertFalse(model.isFilterSavePromptPresented)
        model.abandonFilterDraft()

        // Brouillon identique : la feuille directement, sans dialogue.
        model.toggleDecisionFilter(.keep)
        XCTAssertTrue(model.canSaveCollection)
        model.openFilterPanel()
        model.requestSavingSmartCollection()
        XCTAssertNotNil(model.collectionDraft)
        XCTAssertFalse(model.isFilterSavePromptPresented, "jamais le dialogue et la feuille ensemble")
        XCTAssertEqual(model.filterPanel.phase, .held)
        model.cancelCollectionDraft()
        XCTAssertEqual(model.filterPanel.phase, .open, "la feuille annulée réaffiche le panneau")

        // Brouillon différent : le dialogue, sans rien appliquer ni abandonner.
        model.setDraftStars(.atLeast(4))
        model.requestSavingSmartCollection()
        XCTAssertTrue(model.isFilterSavePromptPresented)
        XCTAssertNil(model.collectionDraft, "une seule surface à la fois")
        XCTAssertNil(model.filterBar.filters.stars, "le dialogue n'applique rien")
        XCTAssertEqual(model.filterPanel.phase, .held)
        model.requestSavingSmartCollection()
        XCTAssertNil(model.collectionDraft, "pas de feuille tant que le dialogue est là")

        // Annuler : le même panneau, le même brouillon.
        model.resolveFilterSavePrompt(.cancel)
        XCTAssertEqual(model.filterPanel.phase, .open)
        XCTAssertEqual(model.filterPanel.draft?.stars, .atLeast(4))
        XCTAssertFalse(model.isFilterSavePromptPresented)

        // Enregistrer les critères appliqués : la feuille sur `filters`, le brouillon gardé ; annuler le réaffiche.
        model.requestSavingSmartCollection()
        model.resolveFilterSavePrompt(.saveApplied)
        let applied = try XCTUnwrap(model.collectionDraft)
        XCTAssertEqual(applied.ruleText, "Décisions : Conserver")
        XCTAssertFalse(model.isFilterSavePromptPresented)
        XCTAssertNil(model.filterBar.filters.stars)
        model.cancelCollectionDraft()
        XCTAssertEqual(model.filterPanel.phase, .open)
        XCTAssertEqual(model.filterPanel.draft?.stars, .atLeast(4), "le brouillon est réaffiché")

        // Appliquer puis enregistrer : la feuille porte la combinaison appliquée ; l'annuler laisse les filtres appliqués.
        model.requestSavingSmartCollection()
        model.resolveFilterSavePrompt(.applyThenSave)
        XCTAssertEqual(model.filterBar.filters.stars, .atLeast(4))
        let both = try XCTUnwrap(model.collectionDraft)
        XCTAssertEqual(both.ruleText, "Décisions : Conserver · Étoiles : Au moins 4 étoiles")
        model.cancelCollectionDraft()
        XCTAssertEqual(model.filterBar.filters.stars, .atLeast(4), "annuler la feuille ne défait pas l'application")
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertTrue(model.collectionLists.collections.isEmpty)

        // Succès : la session se termine, le brouillon ne recrée pas les pastilles.
        model.openFilterPanel()
        model.toggleDraftDecision(.maybe)
        model.requestSavingSmartCollection()
        model.resolveFilterSavePrompt(.saveApplied)
        model.setCollectionDraftName("À garder")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        XCTAssertEqual(model.filterPanel.phase, .absent)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.filterChips, [])
        XCTAssertEqual(model.collectionLists.collections.count, 1)
    }

    /// Un échec du mot-clé pendant « Appliquer puis enregistrer » n'ouvre aucune feuille et n'écrit rien.
    func testAKeywordFailureDuringApplyThenSaveOpensNoSheetAndWritesNothing() async throws {
        try await prepare()
        model.toggleDecisionFilter(.keep)
        try breakKeywordTable()
        model.openFilterPanel()
        model.setDraftKeyword(architecture)
        model.requestSavingSmartCollection()
        XCTAssertTrue(model.isFilterSavePromptPresented)
        model.resolveFilterSavePrompt(.applyThenSave)
        XCTAssertNil(model.collectionDraft, "aucune feuille")
        XCTAssertNil(model.filterBar.filters.keyword, "aucun champ écrit")
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep])
        XCTAssertTrue(model.collectionLists.collections.isEmpty, "aucune collection créée")
        XCTAssertEqual(model.filterPanel.phase, .open, "le panneau revient avec son brouillon")
        XCTAssertEqual(model.filterPanel.draft?.keyword, architecture)
        XCTAssertFalse(model.isFilterSavePromptPresented)
        XCTAssertNotNil(model.keywordError)
    }

    /// Changer de bibliothèque termine la session et ferme le dialogue.
    func testChangingLibraryEndsTheSessionAndClosesTheSaveDialog() async throws {
        await model.add(folder: host.other.root)
        await host.waitUntil { self.model.libraryList.libraries.count == 2 }
        let first = try XCTUnwrap(model.selectedLibraryID)
        model.select(libraryID: first)
        model.toggleDecisionFilter(.keep)
        model.openFilterPanel()
        model.setDraftStars(.atLeast(2))
        model.requestSavingSmartCollection()
        XCTAssertTrue(model.isFilterSavePromptPresented)
        let other = try XCTUnwrap(model.libraryList.libraries.first { $0.id != first })
        model.select(libraryID: other.id)
        XCTAssertFalse(model.isFilterSavePromptPresented, "le dialogue est fermé")
        XCTAssertEqual(model.filterPanel.phase, .absent, "la session est terminée")
        XCTAssertNil(model.collectionDraft)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertFalse(model.keywordList.isOpen)
        model.select(libraryID: first)
        XCTAssertEqual(model.filterPanel.phase, .absent, "l'ancien brouillon ne revient pas")
    }

    /// T030 : l'état actif se lit sans la couleur (badge, sections, enregistrement, dialogue). Textes purs.
    func testActiveStatesAreSpokenInWordsAndNotOnlyShownInColor() {
        XCTAssertEqual(FilterBarText.badgeValue(1), "1 filtre appliqué")
        XCTAssertEqual(FilterBarText.badgeValue(5), "5 filtres appliqués")
        XCTAssertEqual(FilterBarText.decisionSummary([]), "Toutes les décisions", "libellé d'absence, jamais une valeur du brouillon")
        XCTAssertEqual(FilterBarText.decisionSummary([.maybe, .keep]), "Conserver, À revoir")
        XCTAssertEqual(FilterBarText.starsSummary(nil), "Toutes les notes")
        XCTAssertEqual(FilterBarText.starsSummary(.atLeast(4)), "Au moins 4 étoiles")
        XCTAssertEqual(FilterBarText.keywordSummary(nil), "Tous les mots-clés")
        XCTAssertEqual(FilterBarText.keywordSummary(architecture), "Lieux › Architecture")
        XCTAssertEqual(FilterBarText.formatsSummary([.png, .jpeg]), "JPEG, PNG")
        XCTAssertEqual(
            FilterBarText.sectionValue(summary: "Conserver", active: true, expanded: false), "Conserver, critère choisi, repliée"
        )
        XCTAssertEqual(
            FilterBarText.sectionValue(summary: "Toutes les notes", active: false, expanded: true), "Toutes les notes, déployée"
        )
        XCTAssertEqual(FilterBarText.saveAccessibility, "Enregistrer comme collection intelligente…")
        XCTAssertEqual(FilterBarText.saveShort, "Collection intelligente…")
        XCTAssertEqual(
            FilterBarText.savePromptTitle,
            "Des modifications de filtres ne sont pas encore appliquées. Quels critères souhaitez-vous enregistrer ?"
        )
        XCTAssertEqual(
            [FilterBarText.applyThenSave, FilterBarText.saveApplied, FilterBarText.cancel],
            ["Appliquer puis enregistrer", "Enregistrer les critères appliqués", "Annuler"]
        )
    }

    /// Fait échouer la lecture des photos d'un mot-clé (la table est renommée, pas détruite) : le seul moyen d'obtenir
    /// l'échec réel de résolution sans doublure du catalogue.
    private func breakKeywordTable() throws {
        let url = try XCTUnwrap(model.catalog?.databaseURL)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        XCTAssertEqual(sqlite3_exec(db, "ALTER TABLE src_tag RENAME TO src_tag_hors_service", nil, nil, nil), SQLITE_OK)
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
        XCTAssertTrue(model.collectionLists.collections.isEmpty)
        model.setCollectionDraftName("Archi à garder")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        let collection = try XCTUnwrap(model.collectionLists.collections.first)
        XCTAssertEqual(collection.collection.name, "Archi à garder")
        XCTAssertEqual(collection.photoCount, 1)
        XCTAssertEqual(model.viewScope.activeCollectionID, collection.id, "la collection est la vue")
        XCTAssertTrue(model.filterBar.filters.isEmpty, "la combinaison est devenue la règle : les chips s'effacent")
        XCTAssertEqual(shown(), [a])

        // Son contenu évolue avec les données : une photo qui remplit la règle l'ajoute, sans rien enregistrer.
        try await decide(b, .keep, expecting: .keep)
        try await rate(b, 4)
        await host.waitUntil { self.shown() == [self.a, self.b] }
        await host.waitUntil { self.model.collectionLists.collections.first?.photoCount == 2 }

        // Les filtres de la barre s'ajoutent dans la collection ; « Tout effacer » ne la quitte pas.
        model.setFilterSearchText("b.jpg")
        XCTAssertEqual(shown(), [b])
        model.clearAllFilters()
        XCTAssertEqual(model.viewScope.activeCollectionID, collection.id)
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
        await host.waitUntil { again.photos.count == SelectionTestHost.paths.count && again.collectionLists.collections.count == 1 }
        XCTAssertTrue(again.filterBar.filters.isEmpty, "les filtres de la barre ne se restaurent pas")
        let reread = try XCTUnwrap(again.collectionLists.collections.first)
        XCTAssertEqual(CoreModelL10n.collectionRuleDisplayText(reread.collection.rule), "Décisions : Conserver · Étoiles : Au moins 4 étoiles · Mot-clé : Lieux › Architecture")
        XCTAssertEqual(reread.photoCount, 2)
        again.selectCollection(id: reread.id)
        await host.waitUntil { Set(again.displayedPhotos.map(\.relativePath)) == [self.a, self.b] }
        again.shutDown()
    }

    /// Les deux boutons écrivent dans le catalogue. Un nouveau modèle, ouvert sur ce même stockage,
    /// retrouve le nom et les critères sur la bibliothèque qui les possède — même si une autre
    /// bibliothèque est la première de la liste. Renommer et supprimer survivent aussi.
    func testBothSaveButtonsPersistNameAndCriteriaAcrossANewModelOnTheOwningLibrary() async throws {
        try await prepare()
        let ownerID = try XCTUnwrap(model.selectedLibraryID)
        let earlier = try TemporaryLibrary(prefix: "aaa-culling-before")
        defer { earlier.remove() }
        try earlier.addImage("only.jpg")
        await model.add(folder: earlier.root)
        await host.waitUntil { self.model.libraryList.libraries.count == 2 && self.model.selectedLibraryID != ownerID }
        let firstListed = try XCTUnwrap(model.libraryList.libraries.first)
        XCTAssertNotEqual(firstListed.id, ownerID, "la bibliothèque qui porte la collection n'est pas la première")
        model.select(libraryID: ownerID)
        await host.waitUntil {
            self.model.selectedLibraryID == ownerID && self.model.photos.count == SelectionTestHost.paths.count
                && self.model.libraryRun.activeRun == nil
        }

        // Bouton d'en-tête : le panneau est fermé.
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(model.filterPanel.phase, .absent)
        model.requestSavingSmartCollection()
        XCTAssertNotNil(model.collectionDraft)
        model.setCollectionDraftName("À garder")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        XCTAssertEqual(model.collectionLists.collections.map(\.collection.name), ["À garder"])
        XCTAssertEqual(model.collectionLists.collections.first.map { CoreModelL10n.collectionRuleDisplayText($0.collection.rule) }, "Décisions : Conserver")

        // Bouton du panneau.
        model.leaveCollection()
        model.toggleDecisionFilter(.reject)
        model.openFilterPanel()
        XCTAssertEqual(model.filterPanel.phase, .open)
        model.requestSavingSmartCollection()
        XCTAssertNotNil(model.collectionDraft)
        model.setCollectionDraftName("Rejetées")
        model.submitCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        XCTAssertEqual(Set(model.collectionLists.collections.map(\.collection.name)), ["À garder", "Rejetées"])

        model.shutDown()
        let again = relaunchedModel()
        await again.start()?.value
        await host.waitUntil {
            again.selectedLibraryID == ownerID && again.collectionLists.collections.count == 2
                && again.photos.count == SelectionTestHost.paths.count
        }
        XCTAssertEqual(again.selectedLibraryID, ownerID, "la bibliothèque affichée revient, pas la première de la liste")
        let stored = try XCTUnwrap(again.catalog?.collections(inLibrary: ownerID))
        XCTAssertEqual(Set(stored.map(\.name)), ["À garder", "Rejetées"])
        XCTAssertEqual(stored.first { $0.name == "À garder" }.map(\.rule).map(CoreModelL10n.collectionRuleDisplayText), "Décisions : Conserver")
        XCTAssertEqual(stored.first { $0.name == "Rejetées" }.map(\.rule).map(CoreModelL10n.collectionRuleDisplayText), "Décisions : Rejeter")
        let otherID = try XCTUnwrap(again.libraryList.libraries.first { $0.id != ownerID }?.id)
        XCTAssertEqual(try again.catalog?.collections(inLibrary: otherID), [])
        let keep = try XCTUnwrap(again.collectionLists.collections.first { $0.collection.name == "À garder" })
        again.selectCollection(id: keep.id)
        await host.waitUntil { Set(again.displayedPhotos.map(\.relativePath)) == [self.a, self.b, self.c] }

        again.beginRenamingCollection(id: keep.id)
        again.setCollectionDraftName("Conservées")
        again.submitCollectionDraft()
        let rejected = try XCTUnwrap(again.collectionLists.collections.first { $0.collection.name == "Rejetées" })
        again.requestCollectionDeletion(id: rejected.id)
        again.confirmCollectionDeletion()
        XCTAssertEqual(again.collectionLists.collections.map(\.collection.name), ["Conservées"])

        again.shutDown()
        let third = relaunchedModel()
        await third.start()?.value
        await host.waitUntil { third.selectedLibraryID == ownerID && third.collectionLists.collections.count == 1 }
        XCTAssertEqual(third.collectionLists.collections.map(\.collection.name), ["Conservées"])
        XCTAssertEqual(third.collectionLists.collections.first.map { CoreModelL10n.collectionRuleDisplayText($0.collection.rule) }, "Décisions : Conserver")
        third.selectCollection(id: try XCTUnwrap(third.collectionLists.collections.first).id)
        await host.waitUntil { Set(third.displayedPhotos.map(\.relativePath)) == [self.a, self.b, self.c] }
        third.shutDown()
    }

    private func relaunchedModel() -> AppModel {
        AppModel(
            catalogDirectory: host.support.appendingPathComponent("catalog"),
            cacheDirectory: host.support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: host.preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
    }

    func testAnOldKeywordCollectionKeepsWorkingAndASavedKeywordAloneStaysTheSameKind() async throws {
        try tag(a, [path]); try tag(b, [path]); try tag(e, ["Portrait"])
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let old = try XCTUnwrap(model.catalog?.createSmartCollection(libraryID: libraryID, name: "Archi", components: architecture))
        await host.waitUntil { self.model.collectionLists.collections.contains { $0.id == old.id } }
        model.selectCollection(id: old.id)
        XCTAssertEqual(shown(), [a, b])
        XCTAssertEqual(model.viewScope.activeCollectionID, old.id)
        // Un filtre de la barre s'ajoute dans l'ancienne collection ; la règle enregistrée ne bouge pas.
        try await decide(a, .keep, expecting: .keep)
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(shown(), [a])
        model.clearAllFilters()
        XCTAssertEqual(shown(), [a, b])
        XCTAssertEqual(try model.catalog?.collections(inLibrary: libraryID).first?.rule, .keyword(components: architecture))

        // Un mot-clé seul, depuis la barre, s'enregistre comme avant : une règle de la version 1.
        model.leaveCollection()
        XCTAssertNil(model.viewScope.activeCollectionID)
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
        await host.waitUntil { self.model.libraryList.libraries.count == 2 }
        let first = try XCTUnwrap(model.selectedLibraryID)
        model.toggleDecisionFilter(.keep)
        model.setFilterSearchText("a")
        XCTAssertFalse(model.filterBar.filters.isEmpty)
        let other = try XCTUnwrap(model.libraryList.libraries.first { $0.id != first })
        model.select(libraryID: other.id)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.filterBar.filterSearchText, "")
        XCTAssertFalse(model.filterBar.isFilterSearchFocused)
        model.select(libraryID: first)
        XCTAssertTrue(model.filterBar.filters.isEmpty, "les filtres ne reviennent pas avec la bibliothèque")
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
