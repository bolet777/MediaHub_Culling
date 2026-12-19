import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 079, CT-1 à CT-4 : comportement **existant** de la recherche par contenu que l'enregistrement
/// en collection va consommer. Écrits avant tout changement de `Sources/` ; ils doivent rester verts après.
@MainActor
final class ContentSearchToCollectionCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func search(_ text: String = "vue") async throws {
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.setFilterSearchMode(.content)
        host.model.setContentSearchDraftText(text)
        host.model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)
    }

    private func coverage() throws -> CoverageReport {
        guard case let .result(_, coverage, _, _, _) = host.model.contentSearch else {
            throw XCTSkip("pas de résultat")
        }
        return coverage
    }

    private func controller() throws -> ContentSearchController {
        try XCTUnwrap(host.model.contentSearchController)
    }

    /// Entrées que la grille montre pendant la recherche, dans l'ordre d'affichage.
    private var displayedIDs: [Int64] { host.model.displayedPhotos.map(\.id) }

    // MARK: CT-1

    /// La grille montre exactement les entrées classées de la fenêtre d'affichage, dans l'ordre du rang.
    func testCT1DisplayedEntriesAreTheRankedPrefixOfTheDisplayWindow() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try await search()
        let controller = try controller()
        let window = controller.displayWindow.visibleCount
        let rankedPrefix = controller.rankedEntries.prefix(window).map(\.entryIdentity)

        XCTAssertFalse(rankedPrefix.isEmpty)
        XCTAssertEqual(displayedIDs, rankedPrefix, "grille = préfixe classé, ordre du rang")
        XCTAssertEqual(host.model.browseEntries.map(\.identity), rankedPrefix)
        XCTAssertEqual(window, min(try coverage().eligible, SearchCut.limit))
    }

    // MARK: CT-2

    /// Pendant une recherche, la cible d'une action groupée est exactement la sélection posée.
    func testCT2ActionTargetIsExactlyTheSelectionAmongResults() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try await search()
        let shown = displayedIDs
        XCTAssertGreaterThanOrEqual(shown.count, 4)
        let picked = [shown[3], shown[1]]
        host.model.applySelection(SelectionState(order: picked, anchor: picked.first))

        XCTAssertEqual(Set(host.model.actionTargetPhotoIDs()), Set(picked))
        XCTAssertEqual(host.model.actionTargetPhotoIDs().count, 2)
        XCTAssertEqual(
            host.model.actionTargetPhotoIDs(), shown.filter(Set(picked).contains),
            "cible dans l'ordre d'affichage"
        )
    }

    // MARK: CT-3

    /// Un filtre actif borne le classement : seules ses entrées sont classées et affichées.
    func testCT3SearchCombinedWithAFilterRanksOnlyTheFilteredEntries() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        let kept = ["2024/03/a.jpg", "vrac/f.jpg", "vrac/h.jpg"]
        try host.select(kept)
        host.model.decide(.keep)
        let keptIDs = Set(try kept.map { try host.id($0) })
        await host.waitUntil { keptIDs.allSatisfy { self.host.model.decisionState.decisions[$0] == .keep } }
        host.model.toggleDecisionFilter(.keep)
        await host.waitUntil { Set(self.host.model.displayedPhotos.map(\.id)) == keptIDs }

        try await search()

        XCTAssertEqual(Set(displayedIDs), keptIDs, "hors filtre : jamais classé ni affiché")
        XCTAssertEqual(try coverage().entriesInView, keptIDs.count)
        XCTAssertTrue(Set(try controller().rankedEntries.map(\.entryIdentity)).isSubset(of: keptIDs))
    }

    // MARK: CT-4

    /// Une photo sans vecteur n'est ni classée ni affichée ; elle est comptée inéligible.
    func testCT4UnanalyzedPhotoIsAbsentFromDisplayedResults() async throws {
        try await ContentSearchTestSupport.indexLibrary(host.model)
        try host.library.addImage("vrac/nouvelle.jpg", shade: 0.5)
        host.model.refresh()
        await host.waitUntil {
            self.host.model.photos.count == SelectionTestHost.paths.count + 1 && self.host.model.libraryRun.activeRun == nil
        }
        let newID = try host.id("vrac/nouvelle.jpg")

        try await search()

        let coverage = try coverage()
        XCTAssertFalse(displayedIDs.isEmpty)
        XCTAssertFalse(displayedIDs.contains(newID), "photo non analysée absente de la grille")
        XCTAssertFalse(try controller().rankedEntries.contains { $0.entryIdentity == newID })
        XCTAssertEqual(coverage.entriesInView, SelectionTestHost.paths.count + 1)
        XCTAssertEqual(coverage.eligible, SelectionTestHost.paths.count)
        XCTAssertEqual(coverage.ineligible.values.reduce(0, +), 1)
    }

    /// Aucun vecteur dans la vue : l'état est un résultat à 0 éligible, et la grille garde **toutes** les
    /// entrées non classées (repli de `applyContentSearchRankingIfNeeded`). L'hypothèse « la grille ne montre
    /// que des photos classées » ne tient donc pas ici : l'enregistrement doit être indisponible (US4).
    func testCT4bNothingAnalyzedKeepsTheUnrankedGrid() async throws {
        ContentSearchTestSupport.attachDeterministicContentSearch(to: host.model)
        host.model.setFilterSearchMode(.content)
        host.model.setContentSearchDraftText("vue")
        host.model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(host.model)

        XCTAssertEqual(try coverage().eligible, 0)
        XCTAssertEqual(try coverage().entriesInView, SelectionTestHost.paths.count)
        XCTAssertTrue(try controller().rankedEntries.isEmpty)
        XCTAssertEqual(displayedIDs.count, SelectionTestHost.paths.count, "grille non classée conservée")
    }
}
