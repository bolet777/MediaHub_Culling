import CullingCore
import Foundation
import XCTest

/// Chaque test démarre en français, quelle que soit la langue laissée par le précédent.
///
/// Inscrit une seule fois par bundle de test, au chargement, par le constructeur de la cible
/// `CullingTestBootstrap` (`Tests/Bootstrap/bootstrap.c`). Une globale Swift paresseuse ne suffit pas : elle ne
/// s'exécute que si quelqu'un la lit.
/// Le bundle de chaînes (`L10n.bundle`) n'est pas concerné : les tests qui le changent le rétablissent eux-mêmes.
public enum TestLanguageBootstrap {
    nonisolated(unsafe) private static var installed = false

    public static func install() {
        guard !installed else { return }
        installed = true
        XCTestObservationCenter.shared.addTestObserver(FrenchLanguageObserver())
    }
}

private final class FrenchLanguageObserver: NSObject, XCTestObservation {
    func testCaseWillStart(_ testCase: XCTestCase) {
        AppLocale.useFrenchForTests()
    }
}

@_cdecl("culling_test_bootstrap")
public func cullingTestBootstrap() {
    TestLanguageBootstrap.install()
}
