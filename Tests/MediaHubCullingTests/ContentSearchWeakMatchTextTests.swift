import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

final class ContentSearchWeakMatchTextTests: XCTestCase {
    func testBannerTextsExactAndForbiddenWords() {
        XCTAssertEqual(
            ContentSearchText.WeakMatch.bannerTitle,
            "Aucune photo ne ressort nettement pour cette requête."
        )
        XCTAssertEqual(
            ContentSearchText.WeakMatch.bannerSubtitle,
            "Les photos ci-dessous sont les plus proches de votre description."
        )
        for lang in ForbiddenJudgementWords.declaredLanguages() {
            L10n.locale = Locale(identifier: lang == "fr" ? "fr_FR" : "en_US")
            let combined = (
                ContentSearchText.WeakMatch.bannerTitle + " "
                + ContentSearchText.WeakMatch.bannerSubtitle
            ).lowercased()
            for word in ForbiddenJudgementWords.words(for: lang, domain: .contentSearch) {
                XCTAssertFalse(combined.contains(word.lowercased()), "[\(lang)] mot interdit : \(word)")
            }
        }
        L10n.resetForTests()
    }

    func testButtonsAccessibility() {
        XCTAssertEqual(ContentSearchText.WeakMatch.showDespiteButton, "Afficher quand même")
        XCTAssertEqual(
            ContentSearchText.WeakMatch.showDespiteAccessibility,
            "Afficher quand même les photos les plus proches."
        )
        XCTAssertEqual(ContentSearchText.WeakMatch.showTwoHundredMore, "Afficher 200 de plus")
    }
}