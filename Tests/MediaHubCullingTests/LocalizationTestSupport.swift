import CullingCore
import XCTest

@testable import MediaHubCulling

private final class FrenchLocalizationObserver: NSObject, XCTestObservation {
    func testCaseWillStart(_ testCase: XCTestCase) {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
    }
}

enum LocalizationTestBootstrap {
    static func activate() {
        XCTestObservationCenter.shared.addTestObserver(FrenchLocalizationObserver())
    }
}

private let _frenchLocalizationForAllMediaHubTests: Void = LocalizationTestBootstrap.activate()