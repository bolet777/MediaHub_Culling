import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 010 (T010) : les textes de la comparaison, **purs**. Ils ne jugent ni ne recommandent aucune photo.
final class CompareTextTests: XCTestCase {
    func testBudgetRefusalRoundsPhotoAndLoadedPixelsUpAndTheTotalDown() {
        XCTAssertEqual(
            CompareText.budgetRefusal(requested: 56_000_000, others: 48_000_000, total: 100_000_000),
            "100 % indisponible pour cette photo : 56 millions de pixels, plus 48 millions déjà chargés pour l'autre photo, dépassent les 100 millions disponibles pour deux photos. Repassez l'autre photo en mode ajusté (Z), puis réessayez."
        )
        let rounded = CompareText.budgetRefusal(requested: 55_000_001, others: 47_000_001, total: 100_999_999)
        XCTAssertTrue(rounded.contains("56 millions de pixels"), "la photo est arrondie vers le haut : \(rounded)")
        XCTAssertTrue(rounded.contains("48 millions déjà chargés"), "ce qui est chargé aussi")
        XCTAssertTrue(rounded.contains("100 millions disponibles"), "le total vers le bas : on ne lit jamais un refus qui n'en serait pas un")
    }

    func testBudgetRefusalGroupsThousandsAndSaysOneMillionInTheSingular() {
        XCTAssertTrue(CompareText.budgetRefusal(requested: 1_000_000, others: 1_000_000, total: 1_000_000).contains("1 million de pixels"))
        XCTAssertTrue(CompareText.budgetRefusal(requested: 1_200_000_000, others: 1, total: 2_000_000_000).contains("1\u{202F}200 millions"))
    }

    func testMarkBannersNameThePhotoAndTellWhenItIsUnavailable() {
        XCTAssertEqual(
            CompareText.markBannerGrid(name: "IMG_1.jpg"),
            "Photo à comparer : IMG_1.jpg. Sélectionnez-en une autre et appuyez sur C. Échap annule."
        )
        XCTAssertEqual(
            CompareText.markBannerViewer(name: "IMG_1.jpg"), "À comparer : IMG_1.jpg. Allez à une autre photo et appuyez sur C."
        )
        XCTAssertTrue(CompareText.markBannerGrid(name: "IMG_1.jpg", unavailable: true).contains("(indisponible)"))
        XCTAssertTrue(CompareText.markBannerViewer(name: "IMG_1.jpg", unavailable: true).contains("(indisponible)"))
    }

    func testPaneAccessibilityTellsSideActiveStateNamePositionDecisionAndLevel() {
        let active = CompareText.paneAccessibility(
            left: false, isActive: true, name: "IMG_3.jpg", position: 3, count: 30, decision: "Conservée",
            indication: "Ajusté : 31 %"
        )
        XCTAssertTrue(active.hasPrefix("Photo de droite, active"), active)
        XCTAssertTrue(active.contains("IMG_3.jpg") && active.contains("Décision : Conservée") && active.contains("Ajusté : 31 %"))
        let inactive = CompareText.paneAccessibility(
            left: true, isActive: false, name: "IMG_2.jpg", position: nil, count: 0, decision: "Sans décision", indication: "100 %"
        )
        XCTAssertTrue(inactive.hasPrefix("Photo de gauche, photo inactive"), inactive)
        XCTAssertTrue(CompareText.backAccessibility(activeName: "IMG_3.jpg").contains("IMG_3.jpg"))
    }

    func testNoTextOfTheSliceJudgesOrRecommendsAPhoto() {
        for lang in ForbiddenJudgementWords.declaredLanguages() {
            L10n.locale = Locale(identifier: lang == "fr" ? "fr_FR" : "en_US")
            let texts: [String] = [
                CompareText.title, CompareText.backToGrid, CompareText.activeLabel, CompareText.inactiveAccessibility,
                CompareText.removedFromList, CompareText.advanceDisabled, CompareText.advanceDisabledHelp, CompareText.help,
                CompareText.helpDetail, CompareText.markedUnavailableNote,
                CompareText.markBannerGrid(name: "a.jpg"), CompareText.markBannerViewer(name: "a.jpg", unavailable: true),
                CompareText.budgetRefusal(requested: 56_000_000, others: 48_000_000, total: 100_000_000),
                CompareText.paneName(left: true), CompareText.paneName(left: false),
            ]
            let words = ForbiddenJudgementWords.words(for: lang, domain: .compare)
            for text in texts {
                XCTAssertNil(
                    ForbiddenJudgementScan.forbiddenWord(in: text, words: words),
                    "[\(lang)] mot de jugement dans « \(text) »"
                )
            }
        }
        L10n.resetForTests()
        let frWords = ForbiddenJudgementWords.words(for: "fr", domain: .compare)
        XCTAssertEqual(ForbiddenJudgementScan.forbiddenWord(in: "La meilleure photo", words: frWords), "meilleure")
        XCTAssertEqual(ForbiddenJudgementScan.forbiddenWord(in: "Photo floue", words: frWords), "floue")
        XCTAssertEqual(ForbiddenJudgementScan.forbiddenWord(in: "Qualité", words: frWords), "qualité")
        XCTAssertNil(
            ForbiddenJudgementScan.forbiddenWord(in: "Contrôle + Tab, Maintenant, Réseau", words: frWords),
            "pas de faux positif sur des mots plus longs"
        )
    }

    func testFixedTextsMatchTheContract() {
        XCTAssertEqual(CompareText.title, "Comparaison")
        XCTAssertEqual(CompareText.activeLabel, "Active")
        XCTAssertEqual(CompareText.advanceDisabled, "Inactif pendant la comparaison")
        XCTAssertEqual(CompareText.removedFromList, "Cette photo n'est plus dans la liste.")
    }
}
