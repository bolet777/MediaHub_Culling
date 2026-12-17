import CullingCore
import XCTest

/// Slice 080, T-Parse : jour civil de prise de vue. Même validité que `CaptureInstantParser`, plus la borne
/// d'années ; le jour est celui écrit, sans fuseau.
final class CaptureDayTests: XCTestCase {
    private func day(_ raw: String) -> String? { CaptureDayParser.day(fromEXIF: raw)?.isoText }

    func testTheDayIsTheOneWrittenWithoutAnyTimeZone() {
        XCTAssertEqual(day("2024:03:17 23:41:05"), "2024-03-17")
        XCTAssertEqual(day("  2024:03:17 23:41:05  "), "2024-03-17")
        XCTAssertEqual(day("2024:03:17T23:41:05"), "2024-03-17")
        XCTAssertEqual(day("2024:03:17 23:41:05.123"), "2024-03-17")
        XCTAssertEqual(day("2024:03:17 23:41:05+09:00"), "2024-03-17", "jour écrit, avant décalage")
        XCTAssertEqual(day("2024:03:17 23:41:05-11:00"), "2024-03-17", "jour écrit, avant décalage")
        XCTAssertEqual(day("2024:03:17 00:00:00Z"), "2024-03-17")
    }

    /// Même table que le parseur d'instant : tout ce qu'il refuse est sans jour ; tout ce qu'il accepte dans les
    /// bornes d'années a un jour.
    func testValidityIsExactlyTheInstantParserOnesPlusTheYearBounds() {
        let values = [
            "2024:03:17 23:41:05", "2024:02:29 12:00:00", "2023:02:29 12:00:00", "2023:02:30 12:00:00",
            "2024:13:01 00:00:00", "2024:00:10 00:00:00", "2024:04:31 00:00:00", "2024:03:17 25:00:00",
            "2024:03:17 23:60:00", "0000:00:00 00:00:00", "2024-03-17 23:41:05", "2024:03:17", "",
            "    :  :     :  :  ", "2024:03:17 23:41:05+25:00", "2024:03:17 23:41:05 garbage", "1970:01:01 00:00:00",
            "1900:02:29 00:00:00", "2000:02:29 00:00:00", "1800:01:01 00:00:00", "2200:12:31 23:59:59",
        ]
        for raw in values {
            let accepted = CaptureInstantParser.parse(raw) != nil
            XCTAssertEqual(CaptureDayParser.day(fromEXIF: raw) != nil, accepted, raw)
        }
    }

    func testYearsOutsideTheBoundsHaveNoDayEvenIfTheInstantParserAcceptsThem() {
        for raw in ["0001:01:01 00:00:00", "1799:12:31 23:59:59", "2201:01:01 00:00:00", "9999:12:31 00:00:00"] {
            XCTAssertNotNil(CaptureInstantParser.parse(raw), raw)
            XCTAssertNil(CaptureDayParser.day(fromEXIF: raw), raw)
        }
        XCTAssertEqual(day("1800:01:01 00:00:00"), "1800-01-01")
        XCTAssertEqual(day("2200:12:31 23:59:59"), "2200-12-31")
    }

    func testASuspiciousButValidDateIsKept() {
        XCTAssertEqual(day("1970:01:01 00:00:00"), "1970-01-01")
    }

    func testOriginalWinsThenDigitizedThenNothing() {
        let march = CaptureDay(year: 2024, month: 3, day: 17)!
        let april = CaptureDay(year: 2024, month: 4, day: 2)!
        XCTAssertEqual(
            CaptureDayParser.read(original: "2024:03:17 10:00:00", digitized: "2024:04:02 10:00:00"), .dated(march, .original)
        )
        XCTAssertEqual(CaptureDayParser.read(original: nil, digitized: "2024:04:02 10:00:00"), .dated(april, .digitized))
        XCTAssertEqual(
            CaptureDayParser.read(original: "0000:00:00 00:00:00", digitized: "2024:04:02 10:00:00"), .dated(april, .digitized),
            "un champ original inutilisable laisse la place au second"
        )
        XCTAssertEqual(CaptureDayParser.read(original: "0000:00:00 00:00:00", digitized: nil), .undated)
        XCTAssertEqual(CaptureDayParser.read(original: nil, digitized: nil), .undated)
    }

    func testTheStoredTextRoundTripsAndSortsLikeTheDays() {
        let days = [
            CaptureDay(year: 1999, month: 12, day: 31)!, CaptureDay(year: 2000, month: 1, day: 1)!,
            CaptureDay(year: 2000, month: 1, day: 2)!, CaptureDay(year: 2000, month: 10, day: 1)!,
        ]
        XCTAssertEqual(days.map(\.isoText), ["1999-12-31", "2000-01-01", "2000-01-02", "2000-10-01"])
        XCTAssertEqual(days.map(\.isoText).sorted(), days.sorted().map(\.isoText))
        for value in days { XCTAssertEqual(CaptureDay(isoText: value.isoText), value) }
        for bad in ["2000-1-01", "2000-02-30", "20000101", "2000/01/01", "1799-12-31", "", "2000-01-01 "] {
            XCTAssertNil(CaptureDay(isoText: bad), bad)
        }
    }
}
