import CullingCore
import XCTest

/// Support de test, cible Core : même garde que `TestLanguageIsolationTests` côté application.
final class CoreTestLanguageIsolationTests: XCTestCase {
    func testA_LeavesEnglishBehindOnPurpose() {
        AppLanguage.apply(.en)
        XCTAssertEqual(AppLanguage.current, .en)
    }

    func testB_StartsInFrenchAgain() {
        XCTAssertEqual(AppLanguage.current, .fr, "la langue du test précédent a fui")
    }
}
