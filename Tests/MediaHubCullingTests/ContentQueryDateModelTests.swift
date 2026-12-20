import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 097, T-Model : la date d'une requête validée dans le champ devient le filtre de date de la 081
/// (`specs/097-dates-dans-la-recherche/spec.md`, US1 à US4, FR-002, FR-006).
/// Jours : a 27/07/2022, b 28/07/2023, c 09/08/2024, d 10/08/2024, f 17/03/2019 ; e lue sans date ; g, h non lues.
@MainActor
final class ContentQueryDateModelTests: XCTestCase {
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
    private func year(_ value: Int) -> CaptureDayRange {
        CaptureDayRange(day(String(format: "%04d-01-01", value)), day(String(format: "%04d-12-31", value)))
    }
    private func ids(_ paths: [String]) throws -> Set<Int64> { Set(try paths.map { try host.id($0) }) }
    private var rankedIDs: Set<Int64> { Set(model.contentSearchController?.rankedEntries.map(\.entryIdentity) ?? []) }
    private var shownIDs: Set<Int64> { Set(model.displayedPhotos.map(\.id)) }
    private var activeText: String? { model.contentSearchController?.activeQueryText }

    private func read(_ path: String, _ capture: CaptureRead) throws {
        let photo = try host.photo(path)
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [], capture: capture
        ), forPhoto: photo.id), .written)
    }

    /// Mode Contenu, texte, Entrée. Sans `waitForResult`, n'attend rien (requête faite d'une date seule).
    private func submitInField(_ text: String, waitForResult: Bool = true) async throws {
        model.setFilterSearchMode(.content)
        model.setContentSearchDraftText(text)
        model.submitFilterSearchField()
        if waitForResult { try await ContentSearchTestSupport.waitForContentSearchResult(model) }
    }

    // MARK: - US1

    func testUS1_TheDateOfTheQueryBecomesTheDateFilterAndOnlyTheRestIsSearched() async throws {
        try await submitInField("anniversaire en 2024")
        XCTAssertEqual(activeText, "anniversaire", "l'année ne part pas au modèle")
        XCTAssertEqual(model.filterBar.filters.captureDays, year(2024))
        XCTAssertEqual(model.filterChips, [.captureDays, .content])
        XCTAssertEqual(FilterBarText.chipTitle(.captureDays, filters: model.filterBar.filters), "2024")
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "anniversaire en 2024", "le champ garde le texte saisi")
        let kept = try ids([c, d])
        await host.waitUntil { self.shownIDs == kept }
        XCTAssertEqual(rankedIDs, kept)
    }

    func testUS1_AnEnglishQueryWorksWhateverTheAppLanguage() async throws {
        try await submitInField("birthday before 2023")
        XCTAssertEqual(activeText, "birthday")
        XCTAssertEqual(model.filterBar.filters.captureDays, CaptureDayRange(day("1800-01-01"), day("2022-12-31")))
        let kept = try ids([a, f])
        await host.waitUntil { self.shownIDs == kept }
        XCTAssertEqual(rankedIDs, kept)
    }

    func testFR002_TheFirstPublishedRankingIsAlreadyLimitedToTheDate() async throws {
        try await submitInField("anniversaire depuis 2023")
        XCTAssertEqual(rankedIDs, try ids([b, c, d]), "le premier classement publié porte déjà sur la vue datée")
    }

    func testUS1_TheQueryDateReplacesADateSetBefore() async throws {
        model.setCaptureDayFilter(year(2022))
        await host.waitUntil { self.model.captureDayStats != nil }
        try await submitInField("mer en 2024")
        XCTAssertEqual(model.filterBar.filters.captureDays, year(2024), "dernier geste")
        XCTAssertEqual(activeText, "mer")
    }

    // MARK: - US2

    func testUS2_RemovingTheDateChipKeepsTheReducedSearch() async throws {
        try await submitInField("affiche 2024")
        XCTAssertEqual(model.filterBar.filters.captureDays, year(2024))
        model.removeFilterChip(.captureDays)
        await host.waitUntil { self.model.displayedPhotos.count == SelectionTestHost.paths.count }
        XCTAssertNil(model.filterBar.filters.captureDays)
        XCTAssertEqual(activeText, "affiche", "Q3 : l'année n'est pas remise dans le texte")
        XCTAssertEqual(model.filterChips, [.content])
    }

    func testUS2_QuotesForceTheYearIntoTheText() async throws {
        try await submitInField("affiche \"2024\"")
        XCTAssertNil(model.filterBar.filters.captureDays)
        XCTAssertEqual(activeText, "affiche 2024")
        XCTAssertEqual(model.filterChips, [.content])
    }

    func testUS2_AnAmbiguousQueryIsSentWhole() async throws {
        try await submitInField("plage 2022 2024")
        XCTAssertNil(model.filterBar.filters.captureDays)
        XCTAssertEqual(activeText, "plage 2022 2024")
    }

    // MARK: - US3 (Q2)

    func testUS3_AQueryMadeOfADateOnlySetsTheDateAndEndsTheContentSearch() async throws {
        try await submitInField("mer")
        XCTAssertTrue(model.isContentSearchActive)
        try await submitInField("2024", waitForResult: false)
        XCTAssertFalse(model.isContentSearchActive, "la nouvelle requête n'a pas de partie contenu")
        XCTAssertEqual(model.filterBar.filters.captureDays, year(2024))
        XCTAssertEqual(model.filterChips, [.captureDays])
        XCTAssertEqual(model.filterBar.contentSearchDraftText, "2024")
        await host.waitUntil { self.shownIDs == (try? self.ids([self.c, self.d])) }
        XCTAssertEqual(shownIDs, try ids([c, d]))
    }

    func testUS3_ADateOnlyQueryWithoutASearchOnlySetsTheDate() async throws {
        try await submitInField("avant 2020", waitForResult: false)
        XCTAssertFalse(model.isContentSearchActive)
        XCTAssertEqual(model.filterBar.filters.captureDays, CaptureDayRange(day("1800-01-01"), day("2019-12-31")))
        XCTAssertEqual(model.filterChips, [.captureDays])
    }

    // MARK: - FR-006

    func testFR006_RetryDoesNotReadADateAgain() async throws {
        try await submitInField("mer en 2024")
        model.removeFilterChip(.captureDays)
        model.retryActiveContentSearch()
        try await ContentSearchTestSupport.waitForContentSearchResult(model)
        XCTAssertEqual(activeText, "mer")
        XCTAssertNil(model.filterBar.filters.captureDays)
    }

    func testFR006_TheNameModeReadsNoDate() {
        model.setFilterSearchMode(.name)
        model.setFilterSearchText("plage en 2024")
        model.submitFilterSearchField()
        XCTAssertEqual(model.filterBar.filters.name, "plage en 2024")
        XCTAssertNil(model.filterBar.filters.captureDays)
    }
}
