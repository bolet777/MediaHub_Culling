import CullingCore
import XCTest

private final class FrenchCoreLocalizationObserver: NSObject, XCTestObservation {
    func testCaseWillStart(_ testCase: XCTestCase) {
        AppLocale.useFrenchForTests()
    }
}

enum CoreLocalizationTestBootstrap {
    static func activate() {
        XCTestObservationCenter.shared.addTestObserver(FrenchCoreLocalizationObserver())
    }
}

private let _frenchCoreLocalizationForAllCullingCoreTests: Void = CoreLocalizationTestBootstrap.activate()