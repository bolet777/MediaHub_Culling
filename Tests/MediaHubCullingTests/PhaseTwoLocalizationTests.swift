import CullingCore
import Foundation
import XCTest
@testable import MediaHubCulling

final class PhaseTwoLocalizationTests: XCTestCase {
    func testFormatPunctuationJoinersFrench() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        defer { L10n.resetForTests() }

        XCTAssertEqual(Format.labelColon("Exposition", "1/60 s"), "Exposition : 1/60 s")
        XCTAssertEqual(Format.middleDotPair("Analyse terminée", "toutes les photos prêtes"), "Analyse terminée · toutes les photos prêtes")
        XCTAssertEqual(Format.emDashPair("photo.dng", "format non pris en charge"), "photo.dng — format non pris en charge")
    }

    func testCaptureAndFileCountsInflectIndependently() {
        XCTAssertEqual(FilterBarText.captureCount(entries: 1, files: 1), "1 prise de vue · 1 fichier")
        XCTAssertEqual(FilterBarText.captureCount(entries: 1, files: 2), "1 prise de vue · 2 fichiers")
        XCTAssertEqual(FilterBarText.captureCount(entries: 2, files: 1), "2 prises de vue · 1 fichier")
        XCTAssertEqual(FilterBarText.captureCount(entries: 2, files: 3), "2 prises de vue · 3 fichiers")
        XCTAssertEqual(
            FilterBarText.headerCount(entries: 1, filesInResult: 1_234, libraryFiles: 12_345, couplePresent: true, filtersEmpty: false),
            "1 prise de vue · 1\u{202F}234 fichiers sur 12\u{202F}345"
        )
    }

    func testKeywordRefreshCountsInflectIndependently() {
        func report(_ reread: Int, _ unreadable: Int) -> String {
            KeywordRefreshText.report(.init(reread: reread, unreadablePhotos: unreadable, notReread: 0))
        }
        let detail = " (image ou sidecar) : c'est signalé dans leur bloc « Mots-clés », elles seront relues à la prochaine actualisation."
        XCTAssertEqual(report(0, 0), "Actualisation terminée : aucune photo relue, rien n'a changé.")
        XCTAssertEqual(report(1, 0), "Actualisation terminée : 1 photo relue.")
        XCTAssertEqual(report(1, 1), "Actualisation terminée : 1 photo relue. 1 photo a un fichier illisible" + detail)
        XCTAssertEqual(report(1, 2), "Actualisation terminée : 1 photo relue. 2 photos ont un fichier illisible" + detail)
        XCTAssertEqual(report(1_234, 1), "Actualisation terminée : 1\u{202F}234 photos relues. 1 photo a un fichier illisible" + detail)
        XCTAssertEqual(report(1_234, 567), "Actualisation terminée : 1\u{202F}234 photos relues. 567 photos ont un fichier illisible" + detail)
    }

    func testCollectionNoticesWithDifferentCountsAndPositionalArguments() {
        let explanation = " Leur appartenance à la collection est ce qu'un rattachement doit leur rendre : elle n'est pas oubliable tant que la photo est en attente. Consultez « Rapprochements » pour la rattacher à un fichier."
        XCTAssertEqual(
            ManualCollectionText.awaitingRelocationNotice(awaiting: 1, forgettable: 2),
            "1 de ces photos attend un rapprochement. « Oublier » ne retire que les 2 autres." + explanation
        )
        XCTAssertEqual(
            ManualCollectionText.awaitingRelocationNotice(awaiting: 2, forgettable: 1),
            "2 de ces photos attendent un rapprochement. « Oublier » ne retire que l'autre." + explanation
        )
        XCTAssertEqual(
            ManualCollectionText.awaitingRelocationNotice(awaiting: 1_234, forgettable: 4_567),
            "1\u{202F}234 de ces photos attendent un rapprochement. « Oublier » ne retire que les 4\u{202F}567 autres." + explanation
        )
        let missing: [MissingMember] = [
            .init(assetID: 1, relativePath: "a.jpg"), .init(assetID: 2, relativePath: "b.jpg"),
            .init(assetID: 3, relativePath: "c.jpg"),
        ]
        XCTAssertTrue(ManualCollectionText.missingNotice(Array(missing.prefix(2)))?.contains("a.jpg et 1 autre.") == true)
        XCTAssertTrue(ManualCollectionText.missingNotice(missing)?.contains("a.jpg et 2 autres.") == true)
    }

    func testRelocationSummaryWithIndependentCounts() {
        let found = "1 photo retrouvée à un nouvel emplacement : vos décisions et vos collections les ont suivies."
        let aside = "2 photos dont le fichier est introuvable ou remplacé"
        let end = " : décisions et collections conservées à part."
        XCTAssertEqual(RelocationText.notice(.summary(.init(relocated: 1))), found)
        XCTAssertEqual(RelocationText.notice(.summary(.init(setAside: 2))), aside + end)
        XCTAssertEqual(
            RelocationText.notice(.summary(.init(relocated: 1, setAside: 2, replaced: 1))),
            found + " " + aside + " (dont 1 remplacée par un autre fichier)" + end
        )
        XCTAssertEqual(
            RelocationText.notice(.summary(.init(relocated: 1, setAside: 2, replaced: 2))),
            found + " " + aside + " (dont 2 remplacées par un autre fichier)" + end
        )
        XCTAssertEqual(
            RelocationText.sidebarLabel(.init(entries: [], setAside: [], appliedTotal: 1, setAsideTotal: 2)),
            "Rapprochements, 1 retrouvée, 2 mises à part"
        )
        XCTAssertEqual(
            RelocationText.sidebarLabel(.init(entries: [], setAside: [], appliedTotal: 2, setAsideTotal: 1)),
            "Rapprochements, 2 retrouvées, 1 mise à part"
        )
    }

    func testFrenchPeriodNamesStayExact() {
        XCTAssertEqual((1...12).map(PeriodText.monthName), [
            "Janvier", "Février", "Mars", "Avril", "Mai", "Juin",
            "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre",
        ])
        XCTAssertEqual(PeriodText.monthName(0), "00")
        XCTAssertEqual(PeriodText.monthLabel(year: 2024, month: 3, count: 8, selected: false, provisional: false), "Mars 2024, 8 photos")
        XCTAssertEqual(PeriodText.name(.month(year: 2024, month: 3)), "mars 2024")
        XCTAssertEqual(PeriodText.withoutMonthTitle, "Sans mois")
        XCTAssertEqual(PeriodText.outsideTitle, "Hors structure")
    }

    func testFrenchExploringFormatsThousandsWithNarrowSpace() {
        L10n.resetForTests()
        XCTAssertEqual(
            LibraryActivityText.exploring(found: 1_234),
            "Exploration de la bibliothèque… 1\u{202F}234 photos trouvées"
        )
    }

    func testEnglishLanguageUnifiesCatalogAndNumberFormatting() {
        L10n.resetForTests()
        AppLanguage.apply(.en)
        defer { L10n.resetForTests() }
        let result = LibraryActivityText.exploring(found: 1_234)
        XCTAssertTrue(result.hasPrefix("[TEST en]"), result)
        XCTAssertTrue(result.contains("1,234"), result)
    }
}
