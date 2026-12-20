import CullingCore
@testable import MediaHubCulling
import XCTest

/// Slice 097, T-Title (décision Q4) : titres de la date pour les années entières et les bornes ouvertes, quelle que
/// soit l'origine de la date (requête ou panneau). Les autres intervalles gardent le titre de la 081.
@MainActor
final class FilterDateTitleTests: XCTestCase {
    private let thin = "\u{2009}–\u{2009}"

    override func tearDown() { AppLocale.useFrenchForTests() }

    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }
    private func range(_ from: String, _ to: String) -> CaptureDayRange { CaptureDayRange(day(from), day(to)) }

    func testFrenchTitles() {
        XCTAssertEqual(FilterDateText.title(range("2024-01-01", "2024-12-31")), "2024")
        XCTAssertEqual(FilterDateText.title(range("2022-01-01", "2025-12-31")), "2022\(thin)2025")
        XCTAssertEqual(FilterDateText.title(range("1800-01-01", "2021-12-31")), "jusqu'en 2021")
        XCTAssertEqual(FilterDateText.title(range("2023-01-01", "2200-12-31")), "depuis 2023")
        XCTAssertEqual(FilterDateText.title(range("1800-01-01", "2024-08-09")), "jusqu'au 9 août 2024")
        XCTAssertEqual(FilterDateText.title(range("2024-07-28", "2200-12-31")), "depuis le 28 juil. 2024")
        XCTAssertEqual(FilterDateText.title(range("1800-01-01", "2200-12-31")), "1800\(thin)2200")
    }

    func testEnglishTitles() {
        AppLanguage.apply(.en)
        XCTAssertEqual(FilterDateText.title(range("2024-01-01", "2024-12-31")), "2024")
        XCTAssertEqual(FilterDateText.title(range("2022-01-01", "2025-12-31")), "2022\(thin)2025")
        XCTAssertEqual(FilterDateText.title(range("1800-01-01", "2021-12-31")), "until 2021")
        XCTAssertEqual(FilterDateText.title(range("2023-01-01", "2200-12-31")), "since 2023")
        XCTAssertEqual(FilterDateText.title(range("1800-01-01", "2024-08-09")), "until Aug 9, 2024")
        XCTAssertEqual(FilterDateText.title(range("2024-07-28", "2200-12-31")), "since Jul 28, 2024")
    }

    func testOtherRangesKeepTheTitleOf081() {
        XCTAssertEqual(FilterDateText.title(CaptureDayRange(day: day("2024-01-01"))), "1 janv. 2024", "un jour reste un jour")
        XCTAssertEqual(FilterDateText.title(range("2024-07-28", "2024-08-09")), "28 juil.\(thin)9 août 2024")
        XCTAssertEqual(FilterDateText.title(range("2024-01-01", "2024-06-30")), "1 janv.\(thin)30 juin 2024", "pas une année entière")
        XCTAssertEqual(FilterDateText.title(range("2024-01-02", "2024-12-31")), "2 janv.\(thin)31 déc. 2024")
    }

    func testTheSummaryOfTheCriteriaUsesTheSameTitle() {
        let criteria = FilterCriteria(captureDays: range("2024-01-01", "2024-12-31"))
        XCTAssertTrue(CoreModelL10n.filterCriteriaSummary(criteria).contains("2024"), CoreModelL10n.filterCriteriaSummary(criteria))
        XCTAssertFalse(CoreModelL10n.filterCriteriaSummary(criteria).contains("janv."), CoreModelL10n.filterCriteriaSummary(criteria))
    }
}
