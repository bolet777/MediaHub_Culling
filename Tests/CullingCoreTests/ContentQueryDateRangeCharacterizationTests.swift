import XCTest
@testable import CullingCore

/// Slice 097, caractérisation (écrite et verte **avant** tout changement de `Sources/`).
/// CT-8 : les intervalles que la grammaire produira sont représentables par le filtre de la 081 tel qu'il est :
/// bornes ouvertes aux limites de `CaptureDay`, années entières, mois de dossier de la 083.
final class ContentQueryDateRangeCharacterizationTests: XCTestCase {
    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }
    private func year(_ value: Int) -> CaptureDayRange { CaptureDayRange(day(String(format: "%04d-01-01", value)), day(String(format: "%04d-12-31", value))) }

    func testCT8_OpenBoundsAreTheLimitsOfACaptureDay() {
        XCTAssertNotNil(CaptureDay(isoText: "1800-01-01"), "borne ouverte basse de « avant A » et « jusqu'à A »")
        XCTAssertNotNil(CaptureDay(isoText: "2200-12-31"), "borne ouverte haute de « après A » et « depuis A »")
        XCTAssertNil(CaptureDay(isoText: "1799-12-31"), "« avant 1800 » ne peut pas être reconnu")
        XCTAssertNil(CaptureDay(isoText: "2201-01-01"), "« après 2200 » ne peut pas être reconnu")
        let before2022 = CaptureDayRange(day("1800-01-01"), day("2021-12-31"))
        XCTAssertTrue(before2022.contains(day("2021-12-31")))
        XCTAssertFalse(before2022.contains(day("2022-01-01")), "« avant » strict : rien de 2022")
    }

    func testCT8_AWholeYearKeepsItsFirstAndLastDayAndNothingAround() {
        let range = year(2024)
        XCTAssertFalse(range.isSingleDay)
        XCTAssertTrue(range.contains(day("2024-01-01")))
        XCTAssertTrue(range.contains(day("2024-12-31")))
        XCTAssertFalse(range.contains(day("2023-12-31")))
        XCTAssertFalse(range.contains(day("2025-01-01")))
        XCTAssertEqual(CaptureDayRange(year(2025).to, year(2022).from), CaptureDayRange(day("2022-01-01"), day("2025-12-31")),
                       "bornes inversées échangées (081, Q3) : « entre 2025 et 2022 » vaut « entre 2022 et 2025 »")
    }

    func testCT8_AWholeYearCoversItsFolderMonthsOnly() throws {
        let range = year(2024)
        let january = try XCTUnwrap(FolderMonth(year: 2024, month: 1))
        let december = try XCTUnwrap(FolderMonth(year: 2024, month: 12))
        let before = try XCTUnwrap(FolderMonth(year: 2023, month: 12))
        let after = try XCTUnwrap(FolderMonth(year: 2025, month: 1))
        XCTAssertTrue(range.admits(.folderMonth(january)))
        XCTAssertTrue(range.admits(.folderMonth(december)))
        XCTAssertFalse(range.admits(.folderMonth(before)))
        XCTAssertFalse(range.admits(.folderMonth(after)))
    }
}
