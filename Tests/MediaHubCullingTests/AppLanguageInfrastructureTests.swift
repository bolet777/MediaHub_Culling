import CullingCore
import Foundation
import XCTest

@testable import MediaHubCulling

final class AppLanguageInfrastructureTests: XCTestCase {
    func testEndToEndEnglishDisplayFormsViaInjectedLanguage() {
        L10n.resetForTests()
        AppLanguage.apply(.en)
        defer { L10n.resetForTests() }

        XCTAssertTrue(Format.photoCount(2).hasPrefix("[TEST en]"))
        XCTAssertEqual(DecisionAction.keep.label, "[TEST en] Conserver")
        XCTAssertEqual(PeriodText.monthName(3), "March")
        XCTAssertEqual(Format.bytes(1_234_567), "1.2 MB")
    }

    func testFormatBytesFrenchRegression() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        XCTAssertEqual(Format.bytes(1_234_567), "1,2\u{202F}Mo")
        XCTAssertEqual(Format.bytes(512), "512\u{00A0}octets")
    }

    func testFormatBytesEnglishWhenLanguageInjected() {
        #if DEBUG
        L10n.resetForTests()
        AppLanguage.forcedLanguageForTests = .en
        AppLanguage.bootstrapForRunningApp()
        defer { L10n.resetForTests() }
        XCTAssertEqual(Format.bytes(1_234_567), "1.2 MB")
        #endif
    }

    func testPeriodMonthNamesEnglishUseLocaleNotHardcodedFrench() {
        #if DEBUG
        L10n.resetForTests()
        AppLanguage.forcedLanguageForTests = .en
        AppLanguage.bootstrapForRunningApp()
        defer { L10n.resetForTests() }
        XCTAssertEqual(PeriodText.monthName(3), "March")
        XCTAssertEqual(PeriodText.monthName(12), "December")
        #endif
    }

    func testCollectionNameSortFrenchOrderStable() {
        AppLocale.useFrenchForTests()
        let names = ["Zoo", "été", "École", "apple"]
        let sorted = names.sorted { AppLocaleSorting.caseInsensitiveAscending($0, $1) }
        XCTAssertEqual(sorted, ["apple", "École", "été", "Zoo"])
    }

    func testCollectionNameSortEnglishDiffersFromByteOrderWhenRelevant() {
        #if DEBUG
        L10n.resetForTests()
        AppLanguage.apply(.en)
        defer { L10n.resetForTests() }
        let names = ["Zoo", "apple", "École"]
        let sorted = names.sorted { AppLocaleSorting.caseInsensitiveAscending($0, $1) }
        XCTAssertEqual(sorted, ["apple", "École", "Zoo"])
        #endif
    }

    func testShippedLanguagesCatalogAndBundleDeclarationsAlign() throws {
        let shipped = Set(AppLanguage.shippedLanguages.map(\.languageCode))
        let catalog = try catalogLanguages()
        XCTAssertTrue(shipped.isSubset(of: catalog), "shipped \(shipped) ⊄ catalogue \(catalog)")

        let root = repositoryRoot()
        for script in ["Scripts/run-app.sh", "Scripts/install-app.sh"] {
            let source = try String(contentsOf: root.appendingPathComponent(script), encoding: .utf8)
            let declared = bundleLocalizationsDeclared(in: source)
            XCTAssertTrue(shipped.isSubset(of: declared), "\(script) : shipped \(shipped) ⊄ plist \(declared)")
            XCTAssertTrue(declared.isSubset(of: catalog), "\(script) : plist \(declared) ⊄ catalogue \(catalog)")
        }
    }

    func testShippedLanguagesHaveNoTestPrefixesOrUntranslatedDuplicates() throws {
        let shipped = AppLanguage.shippedLanguages.map(\.languageCode)
        let allowlist = try translationIdentityAllowlist()
        let strings = try catalogStrings()
        let reference = "fr"

        for lang in shipped where lang != reference {
            for (key, value) in strings {
                guard let entry = value as? [String: Any],
                      let localizations = entry["localizations"] as? [String: Any]
                else { continue }
                let refText = localizedSample(in: localizations[reference])
                let locText = localizedSample(in: localizations[lang])
                guard !refText.isEmpty, !locText.isEmpty else { continue }
                XCTAssertFalse(
                    locText.hasPrefix("[TEST"),
                    "\(key) / \(lang) encore en fixture : \(locText.prefix(40))"
                )
                if allowlist.contains(key) { continue }
                XCTAssertNotEqual(
                    locText, refText,
                    "\(key) / \(lang) identique au français sans être dans l'allowlist"
                )
            }
        }
    }

    private func catalogSourceURL() throws -> URL {
        repositoryRoot()
            .appendingPathComponent("Sources/MediaHubCulling/Resources/Localizable.xcstrings")
    }

    private func catalogStrings() throws -> [String: Any] {
        let data = try Data(contentsOf: try catalogSourceURL())
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return json?["strings"] as? [String: Any] ?? [:]
    }

    private func catalogLanguages() throws -> Set<String> {
        let strings = try catalogStrings()
        var langs = Set<String>()
        for (_, value) in strings {
            guard let entry = value as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any] else { continue }
            langs.formUnion(localizations.keys)
        }
        langs.insert("fr")
        return langs
    }

    private func translationIdentityAllowlist() throws -> Set<String> {
        let url = repositoryRoot()
            .appendingPathComponent("Tests/Support/shipped-translation-identity-allowlist.json")
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let keys = json?["keys"] as? [String] ?? []
        return Set(keys)
    }

    private func bundleLocalizationsDeclared(in script: String) -> Set<String> {
        guard let range = script.range(of: "CFBundleLocalizations") else { return [] }
        let tail = script[range.upperBound...]
        guard let open = tail.range(of: "<array>"),
              let close = tail.range(of: "</array>")
        else { return [] }
        let block = tail[open.upperBound..<close.lowerBound]
        var codes: Set<String> = []
        let pattern = try? NSRegularExpression(pattern: #"<string>([^<]+)</string>"#)
        let ns = NSRange(block.startIndex..., in: block)
        pattern?.enumerateMatches(in: String(block), range: ns) { match, _, _ in
            guard let match, let r = Range(match.range(at: 1), in: block) else { return }
            codes.insert(String(block[r]))
        }
        return codes
    }

    private func localizedSample(in localization: Any?) -> String {
        guard let loc = localization as? [String: Any] else { return "" }
        if let unit = loc["stringUnit"] as? [String: Any],
           let value = unit["value"] as? String { return value }
        if let plural = (loc["variations"] as? [String: Any])?["plural"] as? [String: Any],
           let other = plural["other"] as? [String: Any],
           let unit = other["stringUnit"] as? [String: Any],
           let value = unit["value"] as? String { return value }
        return ""
    }

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}