import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 065 — parcours bout en bout de la session de filtres (manque F3 de l'audit) : panneau ouvert, mode
/// Contenu, tri de proximité, pastilles, feuille de nom, vue agrandie et retour du focus. Modèle réel, catalogue,
/// dossier et préférences temporaires ; recherche par contenu déterministe.
@MainActor
final class FilterSessionFlowTests: XCTestCase {
    private var support: URL!
    private var library: TemporaryLibrary!
    private var model: AppModel!
    private var preferences: UserDefaults!
    private var suite: String!

    override func setUp() async throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("filter-session-flow-\(UUID().uuidString)")
        library = try TemporaryLibrary(prefix: "filter-session-flow-lib")
        try library.addImage("2024/01/a.jpg", shade: 0.2)
        try library.addImage("2024/01/b.jpg", shade: 0.5)
        try library.addImage("2024/01/c.jpg", shade: 0.8)
        suite = "filter-session-flow-\(UUID().uuidString)"
        preferences = UserDefaults(suiteName: suite)!
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.count < 3, Date() < deadline { await Task.yield() }
        try await ContentSearchTestSupport.indexLibrary(model)
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model)
    }

    override func tearDown() {
        model?.shutDown()
        library?.remove()
        try? FileManager.default.removeItem(at: support)
        if let suite { UserDefaults().removePersistentDomain(forName: suite) }
    }

    private func startContentSearch(_ text: String = "ciel") async throws {
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText(text)
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
    }

    // MARK: Panneau + contenu + proximité + pastilles + focus

    func testApplyingADraftDuringAProximitySearchKeepsTheProximitySortAndDoesNotWriteThePreference() async throws {
        try await startContentSearch()
        XCTAssertTrue(model.isProximitySearchActive)
        XCTAssertEqual(model.contentSearchState.contentSearchSessionSort, .proximity)
        let storedSort = preferences.object(forKey: LibraryPresentationPreference.sortDefaultsKey) as? String
        let direction = model.presentation.sortDirection

        model.openFilterPanel()
        XCTAssertTrue(model.isFilterPanelOpen)
        let panelToken = model.filterPanelFocusToken
        model.toggleDraftDecision(.keep)
        XCTAssertTrue(model.filterBar.filters.decisions.isEmpty, "le brouillon ne filtre pas")
        XCTAssertEqual(model.filterChips, [.content])

        let grid = model.gridFocusToken
        XCTAssertTrue(model.applyFilterDraft())
        XCTAssertFalse(model.isFilterPanelOpen)
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep])
        XCTAssertEqual(Set(model.filterChips), [.decision(.keep), .content])
        XCTAssertEqual(model.appliedFilterCount, 2)
        XCTAssertEqual(model.contentSearchState.contentSearchSessionSort, .proximity, "le tri de proximité reste")
        XCTAssertEqual(model.presentation.sortDirection, direction)
        XCTAssertEqual(
            preferences.object(forKey: LibraryPresentationPreference.sortDefaultsKey) as? String, storedSort,
            "appliquer un brouillon n'écrit pas la préférence de tri"
        )
        XCTAssertGreaterThan(model.gridFocusToken, grid, "le clavier revient à la grille")
        XCTAssertEqual(model.filterPanelFocusToken, panelToken, "appliquer ne rend pas le focus au panneau")
        XCTAssertEqual(model.sortMenuChoices.first?.id, .relevance)
        XCTAssertEqual(model.sortMenuChoices.first?.selected, true)
    }

    func testRemovingAChipWhilePanelIsOpenEndsTheSessionAndReturnsTheKeyboardToTheGrid() async throws {
        try await startContentSearch()
        model.toggleDecisionFilter(.keep)
        model.openFilterPanel()
        model.toggleDraftDecision(.reject)
        let grid = model.gridFocusToken
        let button = model.filtersButtonFocusToken

        model.removeFilterChip(.decision(.keep))
        XCTAssertFalse(model.filterPanel.isPresent, "le reste du brouillon est abandonné")
        XCTAssertTrue(model.filterBar.filters.decisions.isEmpty, "l'effet immédiat est écrit, le brouillon ne l'est pas")
        XCTAssertTrue(model.isContentSearchActive)
        XCTAssertGreaterThan(model.gridFocusToken, grid)
        XCTAssertEqual(model.filtersButtonFocusToken, button)

        model.openFilterPanel()
        XCTAssertNil(model.filterPanel.draft?.decisions.first, "un brouillon abandonné ne revient pas")
    }

    /// Slice 096 (D7) : le menu Trier est natif et ne signale pas son ouverture. L'abandon du brouillon passe au
    /// **choix** d'une option, avec les mêmes garanties qu'avant (focus non rendu à « Filtres », rien d'écrit).
    func testChoosingASortOptionAbandonsTheDraftWithoutReturningFocusToFilters() async throws {
        try await startContentSearch()
        model.openFilterPanel()
        model.toggleDraftDecision(.keep)
        let button = model.filtersButtonFocusToken
        let descending = try XCTUnwrap(model.sortMenuChoices.first { $0.id == .descending })
        descending.action()
        XCTAssertFalse(model.filterPanel.isPresent)
        XCTAssertEqual(model.filtersButtonFocusToken, button)
        XCTAssertTrue(model.filterBar.filters.decisions.isEmpty)
        XCTAssertEqual(model.contentSearchState.contentSearchSessionSort, .pathDescending, "le choix s'applique")
        try XCTUnwrap(model.sortMenuChoices.first { $0.id == .relevance }).action()
        XCTAssertEqual(model.contentSearchState.contentSearchSessionSort, .proximity)
    }

    func testClosingThePanelReturnsFocusToFiltersAndWritesNothing() async throws {
        try await startContentSearch()
        model.openFilterPanel()
        model.toggleDraftDecision(.maybe)
        let button = model.filtersButtonFocusToken
        model.abandonFilterDraft()
        XCTAssertFalse(model.filterPanel.isPresent)
        XCTAssertTrue(model.filterBar.filters.decisions.isEmpty)
        XCTAssertEqual(model.filtersButtonFocusToken, button + 1)
        XCTAssertEqual(model.filterChips, [.content])
    }

    // MARK: Feuille de nom et vue agrandie

    func testCancellingTheNameSheetBringsThePanelBackWithTheSameDraft() {
        model.toggleDecisionFilter(.keep)
        model.openFilterPanel()
        model.toggleDraftDecision(.reject)
        model.requestSavingSmartCollection()
        XCTAssertTrue(model.isFilterSavePromptPresented)

        model.resolveFilterSavePrompt(.saveApplied)
        XCTAssertNotNil(model.collectionDraft, "la feuille s'ouvre sur les critères appliqués")
        XCTAssertFalse(model.isFilterPanelOpen, "le panneau est tenu sous la feuille")
        let token = model.filterPanelFocusToken

        model.cancelCollectionDraft()
        XCTAssertNil(model.collectionDraft)
        XCTAssertTrue(model.isFilterPanelOpen)
        XCTAssertEqual(model.filterPanel.draft?.decisions, [.keep, .reject])
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep], "rien d'appliqué")
        XCTAssertEqual(model.filterPanelFocusToken, token + 1, "le panneau reprend le clavier")
    }

    func testThePromptCancelReturnsToThePanel() {
        model.toggleDecisionFilter(.keep)
        model.openFilterPanel()
        model.toggleDraftDecision(.reject)
        model.requestSavingSmartCollection()
        let token = model.filterPanelFocusToken
        model.resolveFilterSavePrompt(.cancel)
        XCTAssertTrue(model.isFilterPanelOpen)
        XCTAssertFalse(model.isFilterSavePromptPresented)
        XCTAssertEqual(model.filterPanelFocusToken, token + 1)
        XCTAssertEqual(model.filterPanel.draft?.decisions, [.keep, .reject])
    }

    func testTheViewerHoldsThePanelAndClosingItRevealsTheSameDraft() {
        model.applySelection(.single(model.displayedPhotos[0].id))
        model.openFilterPanel()
        model.toggleDraftDecision(.keep)
        model.openViewer()
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        XCTAssertFalse(model.isFilterPanelOpen)
        XCTAssertTrue(model.filterPanel.isPresent, "tenue, pas vidée")
        let token = model.filterPanelFocusToken

        model.closeViewer()
        XCTAssertTrue(model.isFilterPanelOpen)
        XCTAssertEqual(model.filterPanel.draft?.decisions, [.keep])
        XCTAssertEqual(model.filterPanelFocusToken, token + 1)
    }

    func testFocusingTheSearchFieldEndsAnOpenSessionButNotAHeldOne() {
        model.openFilterPanel()
        model.toggleDraftDecision(.keep)
        model.setFilterSearchFocused(true)
        XCTAssertFalse(model.filterPanel.isPresent)

        model.setFilterSearchFocused(false)
        model.toggleDecisionFilter(.keep)
        model.openFilterPanel()
        model.toggleDraftDecision(.reject)
        model.requestSavingSmartCollection()
        model.setFilterSearchFocused(true)
        XCTAssertTrue(model.filterPanel.isPresent, "une session tenue par le dialogue reste")
    }
}
