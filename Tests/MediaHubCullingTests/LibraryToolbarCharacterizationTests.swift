import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 096 : caractérisation **avant** le déplacement des commandes dans la barre d'outils native.
/// Ce qui est fixé ici doit survivre tel quel (SC-001) : le texte du sous-titre, l'effet des choix de Trier et
/// d'Affichage, les intentions du champ de recherche, le compte de « Filtres », et les libellés de la barre en
/// français et en anglais. Aucune assertion ne dépend de l'endroit où les commandes sont dessinées.
/// Modèle réel, catalogue, dossier et préférences temporaires (`SelectionTestHost`, huit photos).
@MainActor
final class LibraryToolbarCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() {
        host?.close()
        host = nil
    }

    private var paths: [String] { model.displayedPhotos.map(\.relativePath) }

    // MARK: - Sous-titre (US1)

    /// Le sous-titre de la barre sera `headerCountText`. Son texte ne change pas avec le déplacement.
    func testTheSubtitleTextIsTheCounterInFrenchAndEnglish() {
        XCTAssertEqual(
            FilterBarText.headerCount(entries: 12_374, filesInResult: 12_374, libraryFiles: 12_374, couplePresent: false, filtersEmpty: true),
            "12\u{202F}374 photos"
        )
        XCTAssertEqual(
            FilterBarText.headerCount(entries: 42, filesInResult: 42, libraryFiles: 3_336, couplePresent: false, filtersEmpty: false),
            "42 photos sur 3\u{202F}336"
        )
        XCTAssertEqual(
            FilterBarText.headerCount(entries: 10_016, filesInResult: 12_374, libraryFiles: 12_374, couplePresent: true, filtersEmpty: true),
            "10\u{202F}016 prises de vue · 12\u{202F}374 fichiers",
            "la maquette de la barre"
        )

        AppLanguage.apply(.en)
        XCTAssertEqual(
            FilterBarText.headerCount(entries: 12_374, filesInResult: 12_374, libraryFiles: 12_374, couplePresent: false, filtersEmpty: true),
            "12,374 photos"
        )
        XCTAssertEqual(
            FilterBarText.headerCount(entries: 42, filesInResult: 42, libraryFiles: 3_336, couplePresent: false, filtersEmpty: false),
            "42 photos of 3,336"
        )
        XCTAssertEqual(
            FilterBarText.headerCount(entries: 10_016, filesInResult: 12_374, libraryFiles: 12_374, couplePresent: true, filtersEmpty: true),
            "10,016 shots · 12,374 files"
        )
    }

    func testTheCounterFollowsTheAppliedFilter() {
        XCTAssertEqual(model.headerCountText, "8 photos")
        model.setFilterSearchText("e.jpg")
        XCTAssertEqual(paths, ["vrac/e.jpg"])
        XCTAssertEqual(model.headerCountText, "1 photo sur 8")
        model.removeFilterChip(.name)
        XCTAssertEqual(model.headerCountText, "8 photos")
    }

    // MARK: - Trier (US2, D5)

    /// Les options du menu, l'option cochée, la valeur accessible du bouton, et surtout l'effet : choisir une option
    /// change l'ordre affiché. Le menu natif utilisera les mêmes `sortMenuChoices`.
    func testChoosingASortOptionChangesTheDisplayedOrderAndMovesTheCheck() throws {
        let ascending = paths
        XCTAssertEqual(ascending, SelectionTestHost.paths.sorted(), "point de départ : croissant par chemin")
        XCTAssertEqual(model.sortMenuChoices.map(\.title), ["Croissant", "Décroissant"])
        XCTAssertEqual(model.sortMenuChoices.map(\.selected), [true, false])
        XCTAssertEqual(model.sortMenuAccessibilityValue, "Croissant")
        let token = model.presentation.revealToken

        try XCTUnwrap(model.sortMenuChoices.first { $0.id == .descending }).action()
        XCTAssertEqual(paths, ascending.reversed(), "décroissant : l'ordre affiché s'inverse")
        XCTAssertEqual(model.presentation.sortDirection, .descending)
        XCTAssertEqual(model.sortMenuChoices.map(\.selected), [false, true])
        XCTAssertEqual(model.sortMenuAccessibilityValue, "Décroissant")
        XCTAssertEqual(model.presentation.revealToken, token &+ 1, "la photo principale est révélée")

        try XCTUnwrap(model.sortMenuChoices.first { $0.id == .descending }).action()
        XCTAssertEqual(model.presentation.revealToken, token &+ 1, "rechoisir l'option cochée ne révèle rien")

        try XCTUnwrap(model.sortMenuChoices.first { $0.id == .ascending }).action()
        XCTAssertEqual(paths, ascending)
        XCTAssertEqual(model.sortMenuChoices.map(\.selected), [true, false])
    }

    // MARK: - Affichage (US2, D5)

    func testChoosingADisplayOptionChangesTheModeAndIsRemembered() {
        XCTAssertEqual(model.presentation.displayMode, .thumbnails)
        let token = model.presentation.revealToken
        let grid = model.gridFocusToken

        model.setDisplayMode(.list)
        XCTAssertEqual(model.presentation.displayMode, .list)
        XCTAssertEqual(model.presentation.revealToken, token &+ 1)
        XCTAssertGreaterThan(model.gridFocusToken, grid, "le clavier revient à la grille après le choix")
        let stored = UserDefaults(suiteName: host.preferencesName)?
            .string(forKey: LibraryPresentationPreference.displayDefaultsKey)
        XCTAssertEqual(stored, LibraryDisplayMode.list.rawValue)

        model.setDisplayMode(.list)
        XCTAssertEqual(model.presentation.revealToken, token &+ 1, "le mode déjà actif ne révèle rien")
        model.setDisplayMode(.thumbnails)
        XCTAssertEqual(model.presentation.displayMode, .thumbnails)
    }

    // MARK: - Champ de recherche (US2)

    func testNameModeFiltersAtOnceAndEnterOrEscapeKeepTheCriterionAndGiveTheKeyboardBack() {
        XCTAssertEqual(model.filterBar.filterSearchMode, .name)
        model.setFilterSearchFocused(true)
        XCTAssertTrue(model.filterBar.isFilterSearchFocused)
        model.setFilterSearchText("e.jpg")
        XCTAssertEqual(paths, ["vrac/e.jpg"], "la frappe filtre aussitôt")
        XCTAssertEqual(model.filterChips, [.name])

        var grid = model.gridFocusToken
        model.submitFilterSearchField()
        XCTAssertFalse(model.filterBar.isFilterSearchFocused, "Entrée rend le clavier")
        XCTAssertGreaterThan(model.gridFocusToken, grid, "à la grille")
        XCTAssertEqual(paths, ["vrac/e.jpg"], "le critère reste")

        model.setFilterSearchFocused(true)
        grid = model.gridFocusToken
        model.leaveFilterSearch()
        XCTAssertFalse(model.filterBar.isFilterSearchFocused, "Échap rend le clavier")
        XCTAssertGreaterThan(model.gridFocusToken, grid)
        XCTAssertEqual(paths, ["vrac/e.jpg"], "le critère reste")

        model.clearActiveSearchFieldDraft()
        XCTAssertEqual(model.filterBar.filterSearchText, "")
        XCTAssertTrue(model.filterChips.isEmpty, "l'effacement retire le critère")
        XCTAssertEqual(paths.count, SelectionTestHost.paths.count)
    }

    func testContentModeTypingRunsNothingAndTheModeSwitchKeepsTheNameCriterion() {
        model.setFilterSearchText("e.jpg")
        model.setFilterSearchMode(.content)
        XCTAssertEqual(model.filterBar.filterSearchMode, .content)
        model.setContentSearchDraftText("ciel")
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "ciel")
        XCTAssertFalse(model.isContentSearchActive, "aucune requête à la frappe")
        XCTAssertEqual(paths, ["vrac/e.jpg"], "le critère de nom reste appliqué en mode Contenu")

        model.clearActiveSearchFieldDraft()
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "")
        XCTAssertEqual(model.filterBar.filterSearchText, "e.jpg", "effacer le brouillon Contenu ne touche pas au nom")

        model.setFilterSearchMode(.name)
        XCTAssertEqual(model.filterBar.filterSearchMode, .name)
        XCTAssertEqual(model.filterBar.filterSearchText, "e.jpg")
    }

    /// ⌘F passera par le même chemin qu'un clic dans le champ : entrer dans le champ abandonne le brouillon.
    func testFocusingTheSearchFieldAbandonsAnOpenFilterDraft() {
        model.openFilterPanel()
        XCTAssertTrue(model.isFilterPanelOpen)
        model.toggleDraftDecision(.keep)
        model.setFilterSearchFocused(true)
        XCTAssertFalse(model.isFilterPanelOpen, "le brouillon est abandonné")
        XCTAssertTrue(model.filterBar.filters.decisions.isEmpty, "rien n'est écrit")
        XCTAssertTrue(model.filterBar.isFilterSearchFocused)
    }

    // MARK: - Filtres (US2)

    func testTheFiltersButtonCountsAppliedConditionsNotTheDraft() {
        XCTAssertEqual(model.appliedFilterCount, 0)
        model.openFilterPanel()
        model.toggleDraftDecision(.keep)
        XCTAssertEqual(model.appliedFilterCount, 0, "le brouillon ne compte pas")
        XCTAssertTrue(model.applyFilterDraft())
        XCTAssertEqual(model.appliedFilterCount, 1)
        model.setFilterSearchText("e.jpg")
        XCTAssertEqual(model.appliedFilterCount, 2)

        model.toggleFilterPanel()
        XCTAssertTrue(model.isFilterPanelOpen, "le bouton ouvre")
        model.toggleFilterPanel()
        XCTAssertFalse(model.isFilterPanelOpen, "second appui : abandon")
    }

    // MARK: - Textes de la barre (US6)

    func testTheToolbarLabelsAndSpokenValuesInFrenchAndEnglish() {
        XCTAssertEqual(FilterBarText.filtersButton, "Filtres")
        XCTAssertEqual(FilterBarText.badgeValue(1), "1 filtre appliqué")
        XCTAssertEqual(FilterBarText.badgeValue(2), "2 filtres appliqués")
        XCTAssertEqual(L10n.text("FilterSearchRow.sortTitle"), "Trier")
        XCTAssertEqual(L10n.text("FilterSearchRow.affichage"), "Affichage")
        XCTAssertEqual(L10n.text("FilterSearchRow.vignettes"), "Vignettes")
        XCTAssertEqual(L10n.text("FilterSearchRow.liste"), "Liste")
        XCTAssertEqual(ContentSearchText.Mode.name, "Nom")
        XCTAssertEqual(ContentSearchText.Mode.content, "Contenu")

        AppLanguage.apply(.en)
        XCTAssertEqual(FilterBarText.filtersButton, "Filters")
        XCTAssertEqual(FilterBarText.badgeValue(1), "1 filter applied")
        XCTAssertEqual(FilterBarText.badgeValue(2), "2 filters applied")
        XCTAssertEqual(L10n.text("FilterSearchRow.sortTitle"), "Sort")
        XCTAssertEqual(L10n.text("FilterSearchRow.affichage"), "View")
        XCTAssertEqual(L10n.text("FilterSearchRow.vignettes"), "Thumbnails")
        XCTAssertEqual(L10n.text("FilterSearchRow.liste"), "List")
        XCTAssertEqual(ContentSearchText.Mode.name, "Name")
        XCTAssertEqual(ContentSearchText.Mode.content, "Content")
        XCTAssertEqual(model.sortMenuChoices.map(\.title), ["Ascending", "Descending"])
    }
}
