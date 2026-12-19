import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SQLite3
import XCTest

/// Slice 081 : filtre par date dans le modèle. Jours posés par `writeKeywordRead` (lecture de la 080), aucune
/// passe de lecture réelle. Les intervalles viennent du formateur du système : espaces fines (U+2009) autour du tiret. a 27/07, b 28/07, c 09/08, d 10/08/2024, f 17/03/2024 ; e lue sans date ; g, h non lues.
@MainActor
final class DateFilterModelTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    private let a = "2024/03/a.jpg", b = "2024/03/b.jpg", c = "2024/03/c.jpg", d = "2024/04/d.jpg"
    private let e = "vrac/e.jpg", f = "vrac/f.jpg", g = "vrac/g.jpg", h = "vrac/h.jpg"

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        try read(a, .dated(day("2024-07-27"), .original))
        try read(b, .dated(day("2024-07-28"), .original))
        try read(c, .dated(day("2024-08-09"), .digitized))
        try read(d, .dated(day("2024-08-10"), .original))
        try read(e, .undated)
        try read(f, .dated(day("2024-03-17"), .original))
    }

    override func tearDown() { host?.close() }

    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }
    private func range(_ from: String, _ to: String) -> CaptureDayRange { CaptureDayRange(day(from), day(to)) }
    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }

    private func read(_ path: String, _ capture: CaptureRead, keywords: [String] = []) throws {
        let photo = try host.photo(path)
        let raw = keywords.enumerated().map { RawKeyword(field: .digiKamTagsList, ord: $0, value: $1) }
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: raw, capture: capture
        ), forPhoto: photo.id), .written)
    }

    /// Versions de règle rangées, lues dans le fichier du catalogue (lecture seule).
    private func storedRuleVersions() throws -> [Int] {
        let url = try XCTUnwrap(model.catalog?.databaseURL)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(db, "SELECT rule_version FROM cull_collection ORDER BY id", -1, &statement, nil), SQLITE_OK)
        defer { sqlite3_finalize(statement) }
        var versions: [Int] = []
        while sqlite3_step(statement) == SQLITE_ROW { versions.append(Int(sqlite3_column_int(statement, 0))) }
        return versions
    }

    private func decide(_ path: String, _ action: DecisionAction, expecting: PhotoDecision?) async throws {
        try host.select([path])
        let id = try host.id(path)
        model.decide(action)
        await host.waitUntil { self.model.decisionState.decisions[id] == expecting }
    }

    private func applyDate(_ range: CaptureDayRange?) async {
        model.setCaptureDayFilter(range)
        await host.waitUntil { self.model.captureDayStats != nil || range == nil }
    }

    // MARK: - US1

    func testUS1_TheIntervalCrossesFoldersAndKeepsBothBounds() async throws {
        await applyDate(range("2024-07-28", "2024-08-09"))
        XCTAssertEqual(shown(), [b, c], "27/07 et 10/08 exclues, bornes incluses, deux dossiers")
        XCTAssertEqual(model.filterChips, [.captureDays])
        XCTAssertEqual(FilterBarText.chipTitle(.captureDays, filters: model.filterBar.filters), "28 juil.\u{2009}–\u{2009}9 août 2024")
    }

    func testUS1_TheDateCombinesWithTheOtherCriteriaAndActsInsideTheScope() async throws {
        try await decide(b, .keep, expecting: .keep)
        try await decide(d, .keep, expecting: .keep)
        await applyDate(range("2024-07-01", "2024-08-31"))
        XCTAssertEqual(shown(), [a, b, c, d])
        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(shown(), [b, d], "ET avec la décision")
        XCTAssertEqual(model.filterChips, [.decision(.keep), .captureDays], "la date vient après le format")

        model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertEqual(shown(), [b], "le dossier 2024/03 puis les filtres : d (2024/04) sort")
    }

    // MARK: - US2

    func testUS2_OneBoundIsThatDayWhicheverBound() async throws {
        model.openFilterPanel()
        model.setDraftCaptureFrom(day("2024-03-17"))
        XCTAssertTrue(model.filterBar.filters.isEmpty, "rien n'est appliqué avant « Appliquer »")
        model.applyFilterDraft()
        await host.waitUntil { self.model.captureDayStats != nil }
        XCTAssertEqual(model.filterBar.filters.captureDays, CaptureDayRange(day: day("2024-03-17")))
        XCTAssertEqual(shown(), [f])
        XCTAssertEqual(FilterBarText.chipTitle(.captureDays, filters: model.filterBar.filters), "17 mars 2024")

        model.openFilterPanel()
        model.setDraftCaptureFrom(nil)
        model.setDraftCaptureTo(day("2024-08-09"))
        model.applyFilterDraft()
        await host.waitUntil { self.shown() == [self.c] }
        XCTAssertEqual(model.filterBar.filters.captureDays, CaptureDayRange(day: day("2024-08-09")), "« au » seul : ce jour-là")
    }

    func testUS2_InvertedBoundsAreSwappedSilently() async throws {
        model.openFilterPanel()
        model.setDraftCaptureFrom(day("2024-08-09"))
        model.setDraftCaptureTo(day("2024-07-28"))
        model.applyFilterDraft()
        await host.waitUntil { self.shown() == [self.b, self.c] }
        XCTAssertEqual(model.filterBar.filters.captureDays, range("2024-07-28", "2024-08-09"))
    }

    // MARK: - US3 et T-Count

    func testUS3_UndatedAndUnreadPhotosAreExcludedAndCountedBeforeTheDateCriterion() async throws {
        XCTAssertNil(model.captureDayExclusionText, "sans critère de date : aucun message")
        await applyDate(range("2024-07-28", "2024-08-09"))
        XCTAssertFalse(shown().contains(e))
        XCTAssertEqual(model.captureDayStats?.undated, 3, "e (sans date), g et h (non lues)")
        XCTAssertEqual(model.captureDayStats?.unread, 2)
        XCTAssertEqual(model.captureDayExclusionText, "3 photos sans date de prise de vue, exclues (dont 2 pas encore lues)")

        // Compté sur la vue **avant** le critère de date : un autre critère réduit le nombre, la date non.
        model.setFilterSearchText("e.jpg")
        XCTAssertEqual(shown(), [])
        XCTAssertEqual(model.captureDayStats?.undated, 1, "seule e reste avant la date")
        XCTAssertEqual(model.captureDayStats?.unread, 0)
        XCTAssertEqual(model.captureDayExclusionText, "1 photo sans date de prise de vue, exclue")
        model.setFilterSearchText("")

        // La lecture avance : le nombre baisse sans geste.
        try read(g, .dated(day("2024-08-01"), .original))
        await host.waitUntil { self.model.captureDayStats?.unread == 1 }
        XCTAssertEqual(shown(), [b, c, g])
        try read(h, .undated)
        await host.waitUntil { self.model.captureDayStats?.unread == 0 }
        XCTAssertEqual(model.captureDayExclusionText, "2 photos sans date de prise de vue, exclues")
    }

    func testUS3_NoMessageWhenEveryPhotoOfTheViewIsDated() async throws {
        model.selectPeriod(.month(year: 2024, month: 3))
        await applyDate(range("2024-07-28", "2024-08-09"))
        XCTAssertEqual(model.captureDayStats?.undated, 0)
        XCTAssertNil(model.captureDayExclusionText)
    }

    // MARK: - US4

    func testUS4_ADateCollectionIsSavedAsVersionThreeCountedLikeItsGridAndReadBack() async throws {
        await applyDate(range("2024-07-28", "2024-08-09"))
        XCTAssertTrue(model.canSaveCollection)
        model.beginSavingCollection()
        XCTAssertEqual(model.collectionDraft?.ruleText, "Date : 28 juil.\u{2009}–\u{2009}9 août 2024")
        model.setCollectionDraftName("Voyage")
        model.submitCollectionDraft()
        let summary = try XCTUnwrap(model.collectionLists.collections.first)
        XCTAssertEqual(summary.photoCount, 2)
        XCTAssertEqual(model.viewScope.activeCollectionID, summary.id)
        XCTAssertTrue(model.filterBar.filters.isEmpty)
        XCTAssertEqual(shown(), [b, c])
        XCTAssertEqual(summary.collection.rule, .combined(FilterCriteria(captureDays: range("2024-07-28", "2024-08-09"))))
        XCTAssertEqual(try storedRuleVersions(), [3])

        // Une photo lue plus tard entre dans la collection : grille et nombre ensemble.
        try read(g, .dated(day("2024-08-01"), .original))
        await host.waitUntil { self.shown() == [self.b, self.c, self.g] && self.model.collectionLists.collections.first?.photoCount == 3 }

        // Rouverte depuis la barre latérale.
        model.clearKeywordFilter()
        XCTAssertEqual(model.displayedPhotoCount, 8)
        model.selectCollection(id: summary.id)
        await host.waitUntil { self.shown() == [self.b, self.c, self.g] }
    }

    func testUS4_CriteriaWithoutADateStayVersionTwo() async throws {
        try await decide(a, .keep, expecting: .keep)
        model.toggleDecisionFilter(.keep)
        model.beginSavingCollection()
        model.setCollectionDraftName("Gardées")
        model.submitCollectionDraft()
        XCTAssertEqual(try storedRuleVersions(), [2])
    }

    // MARK: - US5

    func testUS5_TheChipRemovesOnlyTheDateAndClearingBothBoundsRemovesIt() async throws {
        try await decide(b, .keep, expecting: .keep)
        model.toggleDecisionFilter(.keep)
        await applyDate(range("2024-07-28", "2024-08-09"))
        XCTAssertEqual(shown(), [b])
        model.removeFilterChip(.captureDays)
        XCTAssertNil(model.filterBar.filters.captureDays)
        XCTAssertEqual(model.filterBar.filters.decisions, [.keep], "les autres critères restent")
        XCTAssertEqual(shown(), [b])

        await applyDate(range("2024-07-28", "2024-08-09"))
        model.openFilterPanel()
        model.setDraftCaptureFrom(nil)
        model.setDraftCaptureTo(nil)
        model.applyFilterDraft()
        XCTAssertNil(model.filterBar.filters.captureDays)
        XCTAssertEqual(model.filterChips, [.decision(.keep)])
    }

    // MARK: - T-Observation

    func testTObservation_DaysAreObservedOnlyWhileADateCriterionIsSet() async throws {
        XCTAssertFalse(model.isObservingCaptureDays, "aucune observation au départ")
        model.toggleDecisionFilter(.keep)
        model.openFilterPanel()
        XCTAssertFalse(model.isObservingCaptureDays, "panneau ouvert sans date : rien")
        model.requestCaptureDaysForPanel()
        XCTAssertTrue(model.isObservingCaptureDays, "la sous-partie Date est visible")
        await host.waitUntil { self.model.captureDayStats != nil }
        model.abandonFilterDraft()
        XCTAssertFalse(model.isObservingCaptureDays, "panneau fermé sans date : arrêt")
        XCTAssertNil(model.captureDayStats)

        await applyDate(range("2024-07-28", "2024-08-09"))
        XCTAssertTrue(model.isObservingCaptureDays)
        model.removeFilterChip(.captureDays)
        XCTAssertFalse(model.isObservingCaptureDays, "critère retiré : arrêt")
    }

    func testTObservation_TheOpeningDaysAreTheFirstAndLastDatedDaysOfTheView() async throws {
        model.openFilterPanel()
        model.requestCaptureDaysForPanel()
        await host.waitUntil { self.model.captureDayStats != nil }
        XCTAssertEqual(model.captureDayOpening.first, day("2024-03-17"))
        XCTAssertEqual(model.captureDayOpening.last, day("2024-08-10"))
        model.abandonFilterDraft()

        model.setFilterSearchText("zzz")
        model.openFilterPanel()
        model.requestCaptureDaysForPanel()
        await host.waitUntil { self.model.captureDayStats != nil }
        XCTAssertEqual(model.captureDayOpening.first, CaptureDayCalendar.today(), "aucune photo datée : aujourd'hui")
    }

    // MARK: - Langue

    func testTheDatesFollowTheAppLanguage() throws {
        let one = CaptureDayRange(day: day("2024-03-17"))
        let span = range("2024-07-28", "2024-08-09")
        XCTAssertEqual(FilterDateText.title(one), "17 mars 2024")
        XCTAssertEqual(FilterDateText.title(span), "28 juil.\u{2009}–\u{2009}9 août 2024")
        AppLanguage.apply(.en)
        defer { AppLocale.useFrenchForTests() }
        XCTAssertEqual(FilterDateText.title(one), "Mar 17, 2024")
        XCTAssertEqual(FilterDateText.title(span), "Jul 28\u{2009}–\u{2009}Aug 9, 2024")
        XCTAssertEqual(FilterDateText.exclusion(undated: 1, unread: 0), "1 photo without a capture date, excluded")
        XCTAssertEqual(
            FilterDateText.exclusion(undated: 1_200, unread: 3),
            "1,200 photos without a capture date, excluded (including 3 not read yet)"
        )
    }

    // MARK: - Fuseau (SC-002)

    func testTheDayNeverSlipsWhateverTheComputerTimeZone() throws {
        let saved = NSTimeZone.default
        defer { NSTimeZone.default = saved }
        for zone in ["Pacific/Kiritimati", "Pacific/Pago_Pago", "America/Montreal", "Asia/Kolkata"] {
            NSTimeZone.default = TimeZone(identifier: zone)!
            for text in ["2024-03-17", "2024-02-29", "1800-01-01", "2200-12-31", "2024-03-10", "2024-11-03"] {
                XCTAssertEqual(CaptureDayCalendar.day(CaptureDayCalendar.date(day(text))), day(text), "\(zone) \(text)")
            }
            XCTAssertEqual(
                CaptureDayCalendar.date(day("2024-03-17")), Date(timeIntervalSince1970: 1_710_633_600),
                "minuit UTC, celui que montre le sélecteur (\(zone))"
            )
            XCTAssertEqual(FilterDateText.title(CaptureDayRange(day: day("2024-03-17"))), "17 mars 2024", zone)
        }
    }
}
