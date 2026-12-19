import CullingCore
@testable import MediaHubCulling
import XCTest

/// Support de test : chaque test repart du français, quelle que soit la langue laissée par le précédent.
/// XCTest exécute les tests d'une classe dans l'ordre de leur nom : `testA…` passe en anglais sans rien
/// rétablir, `testB…` doit pourtant démarrer en français. Lancé seul, `testB…` passe aussi : la garde porte
/// sur l'enchaînement.
@MainActor
final class TestLanguageIsolationTests: XCTestCase {
    func testA_LeavesEnglishBehindOnPurpose() {
        AppLanguage.apply(.en)
        XCTAssertEqual(AppLanguage.current, .en)
        XCTAssertEqual(FilterBarText.filtersButton, "Filters")
    }

    func testB_StartsInFrenchAgain() {
        XCTAssertEqual(AppLanguage.current, .fr, "la langue du test précédent a fui")
        XCTAssertEqual(FilterBarText.filtersButton, "Filtres")
    }
}
