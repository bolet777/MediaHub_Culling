import CullingCore
import Foundation
import XCTest

@testable import MediaHubCulling

final class AppLanguageInfrastructureTests: XCTestCase {
    func testEndToEndEnglishDisplayFormsViaInjectedLanguage() {
        L10n.resetForTests()
        AppLanguage.apply(.en)
        defer { L10n.resetForTests() }

        XCTAssertEqual(Format.photoCount(0), "0 photos")
        XCTAssertEqual(Format.photoCount(1), "1 photo")
        XCTAssertEqual(Format.photoCount(2), "2 photos")
        XCTAssertEqual(Format.photoCount(5), "5 photos")
        XCTAssertEqual(Format.photoCount(1_000), "1,000 photos")
        XCTAssertEqual(DecisionAction.keep.label, "Keep")
        XCTAssertEqual(DecisionAction.maybe.label, "To review")
        XCTAssertEqual(DecisionAction.reject.label, "Reject")
        XCTAssertEqual(DecisionAction.clear.label, "Undecided")
        XCTAssertEqual(GroupActionText.panelTitle(count: 1), "1 photo selected")
        XCTAssertEqual(GroupActionText.panelTitle(count: 3), "3 photos selected")
        XCTAssertEqual(
            LibraryActivityText.exploring(found: 1_234),
            "Exploring the library… 1,234 photos found"
        )
        let months = (1...12).map { PeriodText.monthName($0) }
        XCTAssertEqual(months, [
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December",
        ])
        XCTAssertEqual(Format.bytes(1_234_567), "1.2 MB")
        XCTAssertEqual(Format.bytes(1_500_000_000), "1.5 GB")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 15, minute: 4))!
        let day = CaptureDay(isoText: "2026-12-07")!
        XCTAssertEqual(FilterDateText.day(day), "Dec 7, 2026")
        let relocation = RelocationText.date(date)
        XCTAssertTrue(relocation.hasPrefix("Dec 7, 2026"), relocation)
        XCTAssertNotEqual(relocation, FilterDateText.day(day))
    }

    func testEnglishRatingGroupSentencesForOneAndFivePhotos() throws {
        L10n.resetForTests()
        AppLanguage.apply(.en)
        defer { L10n.resetForTests() }
        let stars = try XCTUnwrap(PhotoRating(3))
        XCTAssertEqual(
            RatingText.groupResult(stars: stars, total: 2, changed: 1, already: 1, missing: 0),
            "1 photo rated 3 stars. 1 already had that rating."
        )
        XCTAssertEqual(
            RatingText.groupResult(stars: stars, total: 10, changed: 5, already: 5, missing: 0),
            "5 photos rated 3 stars. 5 already had that rating."
        )
        XCTAssertEqual(
            RatingText.groupResult(stars: nil, total: 2, changed: 1, already: 1, missing: 0),
            "Ratings removed for 1 photo. 1 already had no rating."
        )
        XCTAssertEqual(
            RatingText.groupResult(stars: nil, total: 10, changed: 5, already: 5, missing: 0),
            "Ratings removed for 5 photos. 5 already had no rating."
        )
        XCTAssertEqual(
            RatingText.groupResult(stars: stars, total: 3, changed: 1, already: 1, missing: 1),
            "1 photo rated 3 stars. 1 already had that rating. 1 no longer exists."
        )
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

    func testPersonNameSortEnglishUsesLocaleOrder() {
        let names = ["Zoo", "apple", "äpple"]
        AppLocale.useFrenchForTests()
        let french = names.sorted { AppLocaleSorting.personDisplayNameAscending($0, $1) }
        XCTAssertEqual(french, ["apple", "Zoo", "äpple"])

        L10n.resetForTests()
        AppLanguage.apply(.en)
        defer { L10n.resetForTests() }
        let english = names.sorted { AppLocaleSorting.personDisplayNameAscending($0, $1) }
        XCTAssertEqual(english, ["apple", "äpple", "Zoo"])
        XCTAssertNotEqual(english, french)
    }

    func testShippedLanguagesCatalogAndBundleDeclarationsAlign() throws {
        let shipped = Set(AppLanguage.shippedLanguages.map(\.languageCode))
        let catalog = try catalogLanguages()
        XCTAssertTrue(shipped.isSubset(of: catalog), "shipped \(shipped) ⊄ catalogue \(catalog)")

        let root = repositoryRoot()
        for script in ["Scripts/run-app.sh", "Scripts/assemble-app.sh"] {
            let source = try String(contentsOf: root.appendingPathComponent(script), encoding: .utf8)
            let declared = bundleLocalizationsDeclared(in: source)
            XCTAssertTrue(shipped.isSubset(of: declared), "\(script) : shipped \(shipped) ⊄ plist \(declared)")
            XCTAssertTrue(declared.isSubset(of: catalog), "\(script) : plist \(declared) ⊄ catalogue \(catalog)")
            XCTAssertTrue(
                source.contains("<key>CFBundleDevelopmentRegion</key><string>fr</string>"),
                "\(script) : la région de développement reste fr"
            )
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
                let refUnits = Dictionary(
                    uniqueKeysWithValues: stringUnits(in: localizations[reference])
                )
                let locUnits = Dictionary(
                    uniqueKeysWithValues: stringUnits(in: localizations[lang])
                )
                XCTAssertEqual(
                    Set(locUnits.keys), Set(refUnits.keys),
                    "\(key) / \(lang) : fragments différents du français"
                )
                for path in refUnits.keys.sorted() {
                    guard let locText = locUnits[path], let refText = refUnits[path] else { continue }
                    XCTAssertFalse(
                        locText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                        "\(key) [\(path)] / \(lang) est vide"
                    )
                    XCTAssertFalse(
                        locText.hasPrefix("[TEST"),
                        "\(key) [\(path)] / \(lang) encore en fixture : \(locText.prefix(40))"
                    )
                    guard locText == refText else { continue }
                    let allowed = allowlist.keys.contains(key) || allowlist.values.contains(locText)
                    XCTAssertTrue(
                        allowed,
                        "\(key) [\(path)] / \(lang) identique au français sans allowlist : \(locText)"
                    )
                }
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

    private struct TranslationIdentityAllowlist {
        var keys: Set<String>
        var values: Set<String>
    }

    private func translationIdentityAllowlist() throws -> TranslationIdentityAllowlist {
        let url = repositoryRoot()
            .appendingPathComponent("Tests/Support/shipped-translation-identity-allowlist.json")
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let keys = json?["keys"] as? [String] ?? []
        let valueEntries = json?["values"] as? [[String: Any]] ?? []
        let values = valueEntries.compactMap { $0["value"] as? String }
        return TranslationIdentityAllowlist(keys: Set(keys), values: Set(values))
    }

    private func stringUnits(in node: Any?, path: String = "") -> [(String, String)] {
        guard let dict = node as? [String: Any] else { return [] }
        var found: [(String, String)] = []
        if let unit = dict["stringUnit"] as? [String: Any], let value = unit["value"] as? String {
            found.append((path.isEmpty ? "value" : path, value))
        }
        for key in dict.keys.sorted() where key != "stringUnit" {
            let child = path.isEmpty ? key : "\(path).\(key)"
            found.append(contentsOf: stringUnits(in: dict[key], path: child))
        }
        return found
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

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}