import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 097, caractérisation (écrite et verte **avant** tout changement de `Sources/`). Tout passe par le **champ**
/// de recherche (mode Contenu, Entrée), le chemin que la slice modifie. Ces faits doivent rester vrais après elle.
/// CT-1 : une requête sans date part telle quelle ; aucune date posée ; le champ garde le texte.
/// CT-2 : une date posée restreint ce que la requête du champ classe ; pastilles `[.captureDays, .content]`.
/// CT-3 : chaque pastille se retire seule.
/// CT-4 : une nouvelle requête sans date ne touche pas à la date posée.
/// CT-5 : « Tout effacer » retire la date et la recherche.
/// CT-6 : en mode Nom, « 2024 » est un critère de nom.
/// CT-7 : « Réessayer » relance le texte actif tel quel, la date ne change pas.
/// Jours : a 27/07/2022, b 28/07/2023, c 09/08/2024, d 10/08/2024, f 17/03/2019 ; e lue sans date ; g, h non lues.
@MainActor
final class ContentQueryDateCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    private let a = "2024/03/a.jpg", b = "2024/03/b.jpg", c = "2024/03/c.jpg", d = "2024/04/d.jpg"
    private let e = "vrac/e.jpg", f = "vrac/f.jpg"

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        try read(a, .dated(day("2022-07-27"), .original))
        try read(b, .dated(day("2023-07-28"), .original))
        try read(c, .dated(day("2024-08-09"), .original))
        try read(d, .dated(day("2024-08-10"), .original))
        try read(e, .undated)
        try read(f, .dated(day("2019-03-17"), .original))
        try await ContentSearchTestSupport.indexLibrary(model)
        ContentSearchTestSupport.attachDeterministicContentSearch(to: model, fixedScore: 0.5)
    }

    override func tearDown() { host?.close() }

    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }
    private var year2024: CaptureDayRange { CaptureDayRange(day("2024-01-01"), day("2024-12-31")) }
    private func ids(_ paths: [String]) throws -> Set<Int64> { Set(try paths.map { try host.id($0) }) }
    private var rankedIDs: Set<Int64> { Set(model.contentSearchController?.rankedEntries.map(\.entryIdentity) ?? []) }
    private var shownIDs: Set<Int64> { Set(model.displayedPhotos.map(\.id)) }

    private func read(_ path: String, _ capture: CaptureRead) throws {
        let photo = try host.photo(path)
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [], capture: capture
        ), forPhoto: photo.id), .written)
    }

    private func applyDate(_ range: CaptureDayRange?) async {
        model.setCaptureDayFilter(range)
        await host.waitUntil { self.model.captureDayStats != nil || range == nil }
    }

    /// Le geste de la personne : mode Contenu, texte, Entrée.
    private func submitInField(_ text: String) async throws {
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText(text)
        model.submitFilterSearchField()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
    }

    // MARK: - CT-1

    func testCT1_AQueryWithoutADateIsSentAsTypedAndSetsNoDate() async throws {
        try await submitInField("  chien sur la plage  ")
        XCTAssertEqual(model.contentSearchController?.activeQueryText, "chien sur la plage", "texte coupé des espaces, rien d'autre")
        XCTAssertNil(model.filterBar.filters.captureDays)
        XCTAssertEqual(model.filterChips, [.content])
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "chien sur la plage", "le champ garde le texte saisi")
        XCTAssertEqual(shownIDs, try ids(SelectionTestHost.paths), "sans date : toute la vue est classée")
    }

    // MARK: - CT-2

    func testCT2_ADateAlreadySetLimitsWhatTheFieldQueryRanks() async throws {
        await applyDate(year2024)
        try await submitInField("anniversaire")
        let kept = try ids([c, d])
        await host.waitUntil { self.shownIDs == kept }
        XCTAssertEqual(rankedIDs, kept, "seules les photos de 2024 sont classées")
        XCTAssertEqual(shownIDs, kept)
        XCTAssertEqual(model.filterChips, [.captureDays, .content], "ordre fixe : la date avant le contenu")
        XCTAssertEqual(model.filterBar.filters.captureDays, year2024)
    }

    // MARK: - CT-3

    func testCT3_RemovingTheDateChipKeepsTheSearchAndItsText() async throws {
        await applyDate(year2024)
        try await submitInField("anniversaire")
        model.removeFilterChip(.captureDays)
        await host.waitUntil { self.model.displayedPhotos.count == SelectionTestHost.paths.count }
        XCTAssertNil(model.filterBar.filters.captureDays)
        XCTAssertTrue(model.isContentSearchActive)
        XCTAssertEqual(model.contentSearchController?.activeQueryText, "anniversaire", "le texte n'est pas changé")
        XCTAssertEqual(model.filterChips, [.content])
    }

    func testCT3_RemovingTheContentChipKeepsTheDate() async throws {
        await applyDate(year2024)
        try await submitInField("anniversaire")
        model.removeFilterChip(.content)
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertEqual(model.filterBar.filters.captureDays, year2024)
        XCTAssertEqual(model.filterChips, [.captureDays])
        XCTAssertEqual(shownIDs, try ids([c, d]))
    }

    // MARK: - CT-4

    func testCT4_ANewQueryWithoutADateKeepsTheDateAlreadySet() async throws {
        await applyDate(year2024)
        try await submitInField("mer")
        try await submitInField("ciel")
        XCTAssertEqual(model.contentSearchController?.activeQueryText, "ciel")
        XCTAssertEqual(model.filterBar.filters.captureDays, year2024)
        XCTAssertEqual(model.filterChips, [.captureDays, .content])
    }

    // MARK: - CT-5

    func testCT5_ClearAllRemovesTheDateAndTheSearch() async throws {
        await applyDate(year2024)
        try await submitInField("anniversaire")
        model.clearAllFilters()
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(model.filterChips, [])
    }

    // MARK: - CT-6

    func testCT6_InNameModeAYearIsAFileNameCriterion() {
        model.setFilterSearchMode(.name)
        model.setFilterSearchText("2024")
        XCTAssertEqual(model.filterBar.filters.name, "2024")
        XCTAssertNil(model.filterBar.filters.captureDays)
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertEqual(model.filterChips, [.name])
    }

    // MARK: - CT-7

    func testCT7_RetryRunsTheActiveTextAgainAndLeavesTheDate() async throws {
        await applyDate(year2024)
        try await submitInField("mer")
        model.retryActiveContentSearch()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        XCTAssertEqual(model.contentSearchController?.activeQueryText, "mer")
        XCTAssertEqual(model.filterBar.filters.captureDays, year2024)
        XCTAssertEqual(rankedIDs, try ids([c, d]))
    }
}
