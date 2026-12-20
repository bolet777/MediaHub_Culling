import CullingCore
import XCTest

/// Slice 097, T-Gram : la grammaire des dates d'une requête par contenu (`specs/097-dates-dans-la-recherche/spec.md`).
/// Année en cours injectée : 2026. `MIN` = 1800-01-01, `MAX` = 2200-12-31.
final class ContentQueryDateTests: XCTestCase {
    private let now = 2026

    private func read(_ query: String, currentYear: Int? = nil) -> ContentQueryDate.Reading {
        ContentQueryDate.read(query, currentYear: currentYear ?? now)
    }

    private func range(_ from: String, _ to: String) -> CaptureDayRange {
        CaptureDayRange(CaptureDay(isoText: from)!, CaptureDay(isoText: to)!)
    }

    private func year(_ value: Int) -> CaptureDayRange {
        range(String(format: "%04d-01-01", value), String(format: "%04d-12-31", value))
    }

    private func years(_ first: Int, _ last: Int) -> CaptureDayRange {
        range(String(format: "%04d-01-01", first), String(format: "%04d-12-31", last))
    }

    private func until(_ value: Int) -> CaptureDayRange { range("1800-01-01", String(format: "%04d-12-31", value)) }
    private func since(_ value: Int) -> CaptureDayRange { range(String(format: "%04d-01-01", value), "2200-12-31") }

    private func assertDate(
        _ query: String, text: String, _ expected: CaptureDayRange, _ form: ContentQueryDate.Form,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let reading = read(query)
        XCTAssertEqual(reading.text, text, "texte de « \(query) »", file: file, line: line)
        XCTAssertEqual(reading.range, expected, "date de « \(query) »", file: file, line: line)
        XCTAssertEqual(reading.form, form, "forme de « \(query) »", file: file, line: line)
    }

    private func assertNoDate(_ query: String, text: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let reading = read(query)
        XCTAssertNil(reading.range, "aucune date dans « \(query) »", file: file, line: line)
        XCTAssertNil(reading.form, file: file, line: line)
        XCTAssertEqual(reading.text, text ?? query, "texte de « \(query) »", file: file, line: line)
    }

    // MARK: - Exemples de référence de la spec

    func testReferenceExamples() {
        assertDate("anniversaire entre 2022 et 2025", text: "anniversaire", years(2022, 2025), .between)
        assertDate("anniversaire en 2024", text: "anniversaire", year(2024), .inYear)
        assertDate("anniversaire 2024", text: "anniversaire", year(2024), .year)
        assertDate("plage avant 2022", text: "plage", until(2021), .before)
        assertDate("plage après 2022", text: "plage", since(2023), .after)
        assertDate("anniversaire -2022", text: "anniversaire", until(2022), .until)
        assertDate("birthday between 2022 and 2025", text: "birthday", years(2022, 2025), .between)
        assertDate("beach before 2022", text: "beach", until(2021), .before)
        assertDate("photos de plage de 2019", text: "photos de plage", year(2019), .year)
        assertDate("plage 2022-2025", text: "plage", years(2022, 2025), .span)
        assertDate("entre 2025 et 2022 mer", text: "mer", years(2022, 2025), .between)
        assertDate("affiche 1984", text: "affiche", year(1984), .year)
        assertNoDate("affiche \"1984\"", text: "affiche 1984")
        assertDate("Peugeot 2008 en 2024", text: "Peugeot 2008", year(2024), .inYear)
        assertNoDate("plage 2022 2024")
        assertNoDate("plage 2030")
        assertNoDate("bateau 1850")
        assertDate("plage avant 1850", text: "plage", until(1849), .before)
        for query in ["route 66", "20245", "A2024", "2024b"] { assertNoDate(query) }
        assertDate("2024", text: "", year(2024), .year)
    }

    // MARK: - Formes explicites, français et anglais

    func testIntervals() {
        assertDate("mer de 2022 à 2025", text: "mer", years(2022, 2025), .fromTo)
        assertDate("mer de 2022 a 2025", text: "mer", years(2022, 2025), .fromTo)
        assertDate("sea from 2022 to 2025", text: "sea", years(2022, 2025), .fromTo)
        assertDate("mer 2022–2025", text: "mer", years(2022, 2025), .span)
        assertDate("mer 2022—2025", text: "mer", years(2022, 2025), .span)
        assertDate("mer 2022 - 2025", text: "mer", years(2022, 2025), .span)
        assertDate("mer 2022 – 2025", text: "mer", years(2022, 2025), .span)
        assertDate("mer entre 2022 et 2022", text: "mer", year(2022), .between)
        assertDate("sea from 2025 to 2022", text: "sea", years(2022, 2025), .fromTo)
    }

    func testOneYearAndOpenBounds() {
        assertDate("sea in 2024", text: "sea", year(2024), .inYear)
        assertDate("plage apres 2022", text: "plage", since(2023), .after)
        assertDate("beach after 2022", text: "beach", since(2023), .after)
        assertDate("plage depuis 2022", text: "plage", since(2022), .since)
        assertDate("beach since 2022", text: "beach", since(2022), .since)
        assertDate("plage 2022-", text: "plage", since(2022), .since)
        assertDate("plage jusqu'à 2022", text: "plage", until(2022), .until)
        assertDate("plage jusqu’à 2022", text: "plage", until(2022), .until)
        assertDate("plage jusqu'en 2022", text: "plage", until(2022), .until)
        assertDate("beach until 2022", text: "beach", until(2022), .until)
        assertDate("-2022 plage", text: "plage", until(2022), .until)
        assertDate("beach of 2019", text: "beach", year(2019), .year)
        assertDate("plage d'2019", text: "plage", year(2019), .year)
    }

    func testCaseAndAccentsAreIgnoredAndTheRestKeepsItsCase() {
        assertDate("Plage APRÈS 2022", text: "Plage", since(2023), .after)
        assertDate("Anniversaire Entre 2022 ET 2025", text: "Anniversaire", years(2022, 2025), .between)
        assertDate("Été En 2024", text: "Été", year(2024), .inYear)
        assertDate("Beach BEFORE 2022", text: "Beach", until(2021), .before)
        assertDate("plage JUSQU'À 2022", text: "plage", until(2022), .until)
    }

    // MARK: - Années permises

    func testExplicitYearsMustGiveValidDays() {
        assertDate("plage avant 1801", text: "plage", until(1800), .before)
        assertNoDate("plage avant 1800")
        assertDate("plage après 2199", text: "plage", since(2200), .after)
        assertNoDate("plage après 2200")
        assertDate("plage en 1800", text: "plage", year(1800), .inYear)
        assertNoDate("plage en 1799")
        assertDate("plage en 2200", text: "plage", year(2200), .inYear)
        assertNoDate("plage en 2201")
        assertDate("plage après 2030", text: "plage", since(2031), .after)
        assertNoDate("plage entre 1799 et 2020")
    }

    func testABareYearLiesBetween1900AndTheCurrentYear() {
        assertNoDate("plage 1899")
        assertDate("plage 1900", text: "plage", year(1900), .year)
        assertDate("plage 2026", text: "plage", year(2026), .year)
        assertNoDate("plage 2027")
        XCTAssertEqual(read("plage 2027", currentYear: 2027).range, year(2027), "l'année en cours est injectée")
        assertNoDate("plage de 2030")
    }

    // MARK: - Règles de choix

    func testR2AnExplicitFormWinsOverBareYears() {
        assertDate("Peugeot 2008 avant 2015", text: "Peugeot 2008", until(2014), .before)
        assertDate("2CV 1990 1995 depuis 2000", text: "2CV 1990 1995", since(2000), .since)
    }

    func testR4TwoExplicitFormsOrTwoBareYearsGiveNothing() {
        assertNoDate("plage en 2022 avant 2025")
        assertNoDate("plage avant 2022 after 2010")
        assertNoDate("plage de 2019 de 2020")
        assertNoDate("plage 2019 de 2020")
    }

    func testR3AnIneligibleBareYearDoesNotCount() {
        assertDate("plage 2030 2024", text: "plage 2030", year(2024), .year)
    }

    func testR5QuotesKeepTheirContentAsText() {
        assertNoDate("affiche « 1984 »", text: "affiche 1984")
        assertNoDate("affiche “1984”", text: "affiche 1984")
        assertNoDate("affiche \"en 1984\"", text: "affiche en 1984")
        assertNoDate("affiche \"1984", text: "affiche 1984")
        assertDate("affiche \"1984\" en 2020", text: "affiche 1984", year(2020), .inYear)
        assertNoDate("\"la mer\"", text: "la mer")
    }

    func testR6TheRestIsCleaned() {
        assertDate("plage, 2024", text: "plage", year(2024), .year)
        assertDate("2024 : plage", text: "plage", year(2024), .year)
        assertDate("plage  en   2024  soleil", text: "plage soleil", year(2024), .inYear)
        assertDate("plage (2024)", text: "plage", year(2024), .year)
        assertDate("plage - 2024", text: "plage", year(2024), .year)
    }

    func testR7TheLongestFormIsRead() {
        assertDate("de 2022 à 2025", text: "", years(2022, 2025), .fromTo)
        assertDate("entre 2022 et 2025", text: "", years(2022, 2025), .between)
    }

    func testDigitsStuckToOtherCharactersAreNotAYear() {
        for query in ["plage 20245", "plage A2024", "plage 2024b", "plage 12024", "plage 2024-25", "plage 2024/2025"] {
            assertNoDate(query)
        }
    }

    func testAQueryWithoutADateComesBackIdentical() {
        for query in ["chien sur la plage", "la  mer", "route 66", "en été", "avant la pluie", "  soleil "] {
            assertNoDate(query)
        }
    }
}
