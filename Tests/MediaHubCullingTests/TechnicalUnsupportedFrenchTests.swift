import CullingCore
import CullingMedia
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
        let lower = (detailText + " " + L10n.text("TechnicalCopy.failedLead")).lowercased()
        for word in TechnicalL10n.forbiddenWords {
            XCTAssertFalse(lower.contains(word), word)
        }
        XCTAssertTrue(detailText.localizedCaseInsensitiveContains("pris en charge"))
    }
}