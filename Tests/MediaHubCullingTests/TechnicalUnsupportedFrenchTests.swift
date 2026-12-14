import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

@testable import MediaHubCulling

/// Régression : le refus « format non pris en charge » reste un texte français complet côté app.
final class TechnicalUnsupportedFrenchTests: XCTestCase {
    override func setUp() {
        super.setUp()
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
    }

    func testUnsupportedFailureNoticeIsNonEmptyAndAvoidsForbiddenWords() {
        for lang in ForbiddenJudgementWords.declaredLanguages() {
            L10n.locale = Locale(identifier: lang == "fr" ? "fr_FR" : "en_US")
            let (_, detail, unsupported) = TechnicalL10n.failureNotice(
                code: "unsupported",
                payload: nil,
                legacyDetail: L10n.text("TechnicalFailure.unsupported")
            )
            XCTAssertTrue(unsupported)
            guard let detailText = detail else {
                XCTFail("détail attendu pour unsupported")
                return
            }
            XCTAssertFalse(detailText.isEmpty)
            if lang == "fr" {
                XCTAssertTrue(detailText.localizedCaseInsensitiveContains("pris en charge"))
            }
            let lower = (detailText + " " + L10n.text("TechnicalCopy.failedLead")).lowercased()
            for word in ForbiddenJudgementWords.words(for: lang, domain: .technical) {
                XCTAssertFalse(lower.contains(word), "[\(lang)] \(word)")
            }
        }
        L10n.resetForTests()
    }
}