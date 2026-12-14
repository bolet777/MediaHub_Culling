import CullingCore
import XCTest

final class AppLanguageTests: XCTestCase {
    override func tearDown() {
        AppLanguage.resetResolutionStateForTests()
        super.tearDown()
    }

    func testResolvingMapsRegionalFrenchToShippedLanguage() {
        XCTAssertEqual(AppLanguage.resolvingLocalizationCode("fr-FR"), .fr)
        XCTAssertEqual(AppLanguage.resolvingLocalizationCode("en_US"), .en)
    }

    func testForcedLanguageForTestsDoesNotRequireShipping() {
        #if DEBUG
        AppLanguage.forcedLanguageForTests = .en
        AppLanguage.bootstrapForRunningApp()
        XCTAssertEqual(AppLanguage.current, .en)
        XCTAssertEqual(AppLocale.formatting.identifier, "en_US")
        #endif
    }

    func testDisplayLocalePerLanguage() {
        XCTAssertEqual(AppLanguage.fr.presentationLocale.identifier, "fr_FR")
        XCTAssertEqual(AppLanguage.en.presentationLocale.identifier, "en_US")
    }

    // MARK: - Résolution (shipped injectable ; indépendant de la langue du Mac)

    func testResolutionFrenchAndEnglishShipped() {
        let shipped: [AppLanguage] = [.fr, .en]
        assertResolves(preferred: ["en-US", "fr-FR"], shipped: shipped, expected: .en)
        assertResolves(preferred: ["en-GB"], shipped: shipped, expected: .en)
        assertResolves(preferred: ["fr-CA"], shipped: shipped, expected: .fr)
        assertResolves(preferred: ["de", "en"], shipped: shipped, expected: .en)
        assertResolves(preferred: ["de"], shipped: shipped, expected: .fr)
        assertResolves(preferred: [], shipped: shipped, expected: .fr)
    }

    func testProductionShippedLanguagesResolveRegionalPreferences() {
        XCTAssertEqual(AppLanguage.shippedLanguages, [.fr, .en])
        let shipped = AppLanguage.shippedLanguages
        assertResolves(preferred: ["en-US"], shipped: shipped, expected: .en)
        assertResolves(preferred: ["en-GB"], shipped: shipped, expected: .en)
        assertResolves(preferred: ["fr-CA"], shipped: shipped, expected: .fr)
        assertResolves(preferred: ["de"], shipped: shipped, expected: .fr)
        assertResolves(preferred: ["en-US", "fr-FR"], shipped: shipped, expected: .en)
        assertResolves(preferred: ["fr-FR", "en-US"], shipped: shipped, expected: .fr)
    }

    func testResolutionFrenchOnlyShipped() {
        let shipped: [AppLanguage] = [.fr]
        assertResolves(preferred: ["en-US", "fr-FR"], shipped: shipped, expected: .fr)
        assertResolves(preferred: ["en-US"], shipped: shipped, expected: .fr)
    }

    func testLegacyInvertedBundleCallWouldPickFrenchOverEnglish() {
        // Ancien code : from: user, forPreferences: shipped → « en-US, fr-FR » donnait fr en priorité.
        let user = ["en-US", "fr-FR"]
        let shipped = ["fr", "en"]
        let legacy = Bundle.preferredLocalizations(from: user, forPreferences: shipped)
        XCTAssertEqual(legacy.first, "fr-FR")
        XCTAssertEqual(
            AppLanguage.resolveDisplayLanguage(preferredLanguageCodes: user, shipped: [.fr, .en]),
            .en
        )
    }

    private func assertResolves(
        preferred: [String],
        shipped: [AppLanguage],
        expected: AppLanguage,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(
            AppLanguage.resolveDisplayLanguage(preferredLanguageCodes: preferred, shipped: shipped),
            expected,
            "preferred=\(preferred) shipped=\(shipped.map(\.languageCode))",
            file: file,
            line: line
        )
    }
}