import CullingCore
import XCTest

/// Slice 007, T003 : les règles de forme de la période de **dossier** (`research.md`, section 2). Pures : des textes,
/// aucun fichier, aucune base.
///
/// Rappel : le classement se fait par le **nom** du dossier. Une année est quatre chiffres ASCII de `0001` à `9999`,
/// sans borne historique : `1080` et `2160` sont donc des années, et ce n'est pas une validation de date de prise de
/// vue.
final class FolderPeriodRulesTests: XCTestCase {
    // MARK: - Année

    func testAYearIsExactlyFourASCIIDigitsFrom0001To9999() {
        for valid in ["0001", "0042", "0999", "1080", "1825", "1826", "2024", "2099", "2100", "2160", "9998", "9999"] {
            XCTAssertEqual(PeriodRules.parseYear(valid), Int(valid), valid)
        }
        XCTAssertEqual(PeriodRules.yearRange, 1 ... 9999, "les deux bornes sont une constante, à un seul endroit")
    }

    func testNoHistoricalBoundIsInventedTheOldAndTheFarAreYearsToo() {
        XCTAssertEqual(PeriodRules.parseYear("0001"), 1)
        XCTAssertEqual(PeriodRules.parseYear("1825"), 1825, "avant la première photographie : un nom de dossier, pas une validation")
        XCTAssertEqual(PeriodRules.parseYear("2100"), 2100)
        XCTAssertEqual(PeriodRules.parseYear("9999"), 9999)
    }

    func testWhatIsNotAYearIsNotRecognized() {
        let refused = [
            "0000",            // zéro : hors de 0001 à 9999
            "10000", "12345",  // cinq chiffres
            "202", "20", "2", "", // moins de quatre chiffres
            "2024 ", " 2024", "20 24", "2024\n", // espaces
            "2024-05", "2024_", "Vacances 2024", "AAAA", "20e4", "0x10", "+202", "-024", "2.24", // autres formes
            "\u{FF12}\u{FF10}\u{FF12}\u{FF14}",       // pleine chasse « ２０２４ »
            "\u{0662}\u{0660}\u{0662}\u{0664}",       // arabo-indiens « ٢٠٢٤ »
            "\u{0968}\u{0966}\u{0968}\u{096A}",       // devanagari
            "20\u{0662}4",                            // mélange
        ]
        for text in refused {
            XCTAssertNil(PeriodRules.parseYear(text), "« \(text) » n'est pas une année")
        }
    }

    // MARK: - Mois

    func testAMonthIsExactlyTwoASCIIDigitsFrom01To12() {
        for month in 1 ... 12 {
            XCTAssertEqual(PeriodRules.parseMonth(String(format: "%02d", month)), month)
        }
    }

    func testWhatIsNotAMonthIsNotRecognized() {
        let refused = [
            "00", "13", "20", "99", "3", "003", "", "1 ", " 1", "1\n",
            "03-Vacances", "03 mars", "Mars", "mars", "mar", "03.", "+3", "-1",
            "\u{FF10}\u{FF13}",   // pleine chasse « ０３ »
            "\u{0660}\u{0663}",   // arabo-indiens « ٠٣ »
            "0\u{0663}",
        ]
        for text in refused {
            XCTAssertNil(PeriodRules.parseMonth(text), "« \(text) » n'est pas un mois")
        }
    }

    // MARK: - Classement d'un chemin

    func testPlacementTableFromTheResearchNote() {
        let table: [(String, Placement)] = [
            // mois
            ("2024/03/a.jpg", .month(year: 2024, month: 3)),
            ("2024/03/Export/Retouchees/b.jpg", .month(year: 2024, month: 3)),
            ("2023/12/x/y/z/profond.png", .month(year: 2023, month: 12)),
            ("2022/01/a.tiff", .month(year: 2022, month: 1)),
            // année sans mois
            ("2024/a.jpg", .yearOnly(year: 2024)),
            ("2024/Divers/c.jpg", .yearOnly(year: 2024)),
            ("2024/13/d.jpg", .yearOnly(year: 2024)),
            ("2024/00/d.jpg", .yearOnly(year: 2024)),
            ("2024/3/e.jpg", .yearOnly(year: 2024)),
            ("2024/03-Vacances/f.jpg", .yearOnly(year: 2024)),
            ("2024/Mars/g.jpg", .yearOnly(year: 2024)),
            // années sans borne historique : ce sont des noms de dossiers
            ("1080/h.jpg", .yearOnly(year: 1080)),
            ("2160/i.jpg", .yearOnly(year: 2160)),
            ("2160/03/j.jpg", .month(year: 2160, month: 3)),
            ("0001/a.jpg", .yearOnly(year: 1)),
            ("9999/12/a.jpg", .month(year: 9999, month: 12)),
            // hors structure
            ("a.jpg", .outside),
            ("0000/k.jpg", .outside),
            ("0000/03/k.jpg", .outside),
            ("10000/l.jpg", .outside),
            ("Archive/2021/05/g.jpg", .outside),
            ("2024-05/j.jpg", .outside),
            ("Vacances 2024/03/k.jpg", .outside),
            ("2024 /03/l.jpg", .outside),
            ("\u{FF12}\u{FF10}\u{FF12}\u{FF14}/03/m.jpg", .outside),
            ("\u{0662}\u{0660}\u{0662}\u{0664}/03/m.jpg", .outside),
        ]
        for (path, expected) in table {
            XCTAssertEqual(PeriodRules.placement(ofRelativePath: path), expected, path)
        }
    }

    func testTheFileIsNeverASegmentAFileNamedLikeAYearOrAMonthIsJustAFile() {
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: "2024"), .outside, "un fichier à la racine nommé 2024")
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: "2024/03"), .yearOnly(year: 2024), "le fichier « 03 » n'est pas le dossier d'un mois")
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: "2024/03/05"), .month(year: 2024, month: 3), "le fichier « 05 » ne change rien")
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: "2024/2024"), .yearOnly(year: 2024))
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: "03/2024/a.jpg"), .outside, "le mois d'abord : pas une année")
    }

    func testARootPathEmptySegmentsAndStraySlashesAreOutside() {
        for path in ["", "/", "a.jpg", "/2024/03/a.jpg", "2024//a.jpg", "2024/03//a.jpg", "2024/03/", "2024/", "//"] {
            XCTAssertEqual(PeriodRules.placement(ofRelativePath: path), .outside, "« \(path) »")
        }
    }

    func testDecomposedAccentsInASubfolderChangeNothing() {
        let composed = "2024/03/\u{00C9}t\u{00E9}/a.jpg"
        let decomposed = "2024/03/E\u{0301}te\u{0301}/a.jpg"
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: composed), .month(year: 2024, month: 3))
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: decomposed), .month(year: 2024, month: 3))
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: "2024/\u{00C9}t\u{00E9}/a.jpg"), .yearOnly(year: 2024))
        XCTAssertEqual(PeriodRules.placement(ofRelativePath: "E\u{0301}te\u{0301}/2024/03/a.jpg"), .outside, "l'année doit être en tête, pas sous un dossier")
    }

    // MARK: - Choix d'une période

    func testAPeriodSelectionContainsExactlyItsPlacements() {
        let month = Placement.month(year: 2024, month: 3)
        let otherMonth = Placement.month(year: 2024, month: 4)
        let otherYear = Placement.month(year: 2023, month: 3)
        let yearOnly = Placement.yearOnly(year: 2024)
        XCTAssertTrue(PeriodSelection.year(2024).contains(month))
        XCTAssertTrue(PeriodSelection.year(2024).contains(yearOnly), "une année = ses mois + « Sans mois »")
        XCTAssertFalse(PeriodSelection.year(2024).contains(otherYear))
        XCTAssertFalse(PeriodSelection.year(2024).contains(.outside))
        XCTAssertTrue(PeriodSelection.month(year: 2024, month: 3).contains(month))
        XCTAssertFalse(PeriodSelection.month(year: 2024, month: 3).contains(otherMonth))
        XCTAssertFalse(PeriodSelection.month(year: 2024, month: 3).contains(otherYear))
        XCTAssertFalse(PeriodSelection.month(year: 2024, month: 3).contains(yearOnly))
        XCTAssertTrue(PeriodSelection.yearWithoutMonth(2024).contains(yearOnly))
        XCTAssertFalse(PeriodSelection.yearWithoutMonth(2024).contains(month))
        XCTAssertFalse(PeriodSelection.yearWithoutMonth(2024).contains(.yearOnly(year: 2023)))
        XCTAssertTrue(PeriodSelection.outside.contains(.outside))
        XCTAssertFalse(PeriodSelection.outside.contains(month))
        XCTAssertFalse(PeriodSelection.outside.contains(yearOnly))
        for selection in [PeriodSelection.year(2024), .month(year: 2024, month: 3), .yearWithoutMonth(2024), .outside] {
            XCTAssertFalse(selection.contains(nil), "une photo inconnue de l'index n'est dans aucune période")
        }
    }
}
