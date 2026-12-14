import CullingCore
import CullingMedia
import Foundation
import XCTest

@testable import MediaHubCulling

final class LocalizationCatalogTests: XCTestCase {
    func testFrenchPilotStringsMatchPriorLiterals() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()

        XCTAssertEqual(Format.photoCount(1), "1 photo")
        XCTAssertEqual(Format.photoCount(2), "2 photos")
        XCTAssertEqual(Format.photoCount(1_234), "1\u{202F}234 photos")

        XCTAssertEqual(DecisionAction.keep.label, "Conserver")
        XCTAssertEqual(GroupActionText.panelTitle(count: 1), "1 photo sélectionnée")
        XCTAssertEqual(GroupActionText.panelTitle(count: 12), "12 photos sélectionnées")
        XCTAssertEqual(GroupActionText.escapeHelp, "Échap : revenir à une seule photo")
        XCTAssertEqual(L10n.text("InspectorFooter.settingsButton"), "Réglages")
        XCTAssertEqual(
            RatingText.groupResult(stars: nil, total: 3, changed: 2, already: 0, missing: 0),
            "Notes retirées pour 2 photos."
        )
    }

    func testFixtureEnglishLocaleChangesPilotWithoutCodeChange() {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        L10n.locale = Locale(identifier: "en")

        XCTAssertTrue(Format.photoCount(2).hasPrefix("[TEST en]"))
        XCTAssertEqual(DecisionAction.keep.label, "[TEST en] Conserver")
        XCTAssertTrue(GroupActionText.panelTitle(count: 3).contains("[TEST en]"))
    }

    func testCatalogCompletenessForDeclaredFrench() throws {
        let strings = try catalogStrings()
        let declared = declaredProductLanguages()

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any] else {
                XCTFail("Clé sans localisations : \(key)")
                continue
            }
            for lang in declared {
                XCTAssertNotNil(localizations[lang], "Clé \(key) sans langue \(lang)")
                let text = localizedSample(in: localizations[lang])
                XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
            }
        }
    }

    func testPluralKeysHaveRequiredCategoriesPerDeclaredLanguage() throws {
        let strings = try catalogStrings()
        let declared = declaredProductLanguages()
        let pluralKeys = try discoverPluralKeys(in: strings)

        for key in pluralKeys {
            guard let entry = strings[key] as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any] else {
                XCTFail("Clé plurielle sans entrée : \(key)")
                continue
            }
            for lang in declared {
                guard let plural = pluralRule(in: localizations[lang]) else {
                    XCTFail("\(key) : pluriel absent pour \(lang)")
                    continue
                }
                XCTAssertNotNil(plural["one"], "\(key) / \(lang)")
                XCTAssertNotNil(plural["other"], "\(key) / \(lang)")
            }
        }
        XCTAssertFalse(pluralKeys.isEmpty)
    }

    func testCatalogKeysMatchCodeUsage() throws {
        let catalogKeys = Set(try catalogStrings().keys)
        let usedKeys = try keysReferencedInSource()
        let missing = usedKeys.subtracting(catalogKeys)
        let orphan = catalogKeys.subtracting(usedKeys)
        XCTAssertTrue(missing.isEmpty, "Clés absentes du catalogue : \(missing.sorted())")
        XCTAssertTrue(orphan.isEmpty, "Clés orphelines dans le catalogue : \(orphan.sorted())")
    }

    func testArgumentSpecifierParityAcrossDeclaredLanguages() throws {
        let strings = try catalogStrings()
        let declared = declaredProductLanguages()
        let specifierPattern = try NSRegularExpression(pattern: #"%[@lldf\d\$]*[@lldf]|%\d+\$[@lldf]"#)

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any] else { continue }
            var perLanguage: [String: [String]] = [:]
            for lang in declared {
                let sample = localizedSample(in: localizations[lang])
                perLanguage[lang] = extractSpecifiers(sample, pattern: specifierPattern)
            }
            let reference = perLanguage[declared[0]] ?? []
            for lang in declared.dropFirst() {
                XCTAssertEqual(
                    perLanguage[lang], reference,
                    "\(key) : spécificateurs différents entre \(declared[0]) et \(lang)"
                )
            }
        }
    }

    private func extractSpecifiers(_ text: String, pattern: NSRegularExpression) -> [String] {
        let range = NSRange(text.startIndex..., in: text)
        var found: [String] = []
        pattern.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let match, let r = Range(match.range, in: text) else { return }
            found.append(String(text[r]))
        }
        return found
    }

    func testResolveStringsBundleFindsEmbeddedCatalogInFakeApp() throws {
        let source = Bundle.module.bundleURL
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))

        let stage = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-l10n-resolve-\(UUID().uuidString)")
        let app = stage.appendingPathComponent("Fake.app")
        let dest = app
            .appendingPathComponent("Contents/Resources/MediaHubCulling_MediaHubCulling.bundle")
        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: dest)

        let appBundle = try XCTUnwrap(Bundle(url: app))
        let resolved = L10n.resolveStringsBundle(main: appBundle)
        XCTAssertNotEqual(resolved.bundleURL, Bundle.module.bundleURL)

        L10n.bundle = resolved
        L10n.locale = Locale(identifier: "fr_FR")
        XCTAssertEqual(L10n.text("DecisionAction.keep.label"), "Conserver")

        try? FileManager.default.removeItem(at: stage)
    }

    func testResolveStringsBundleDoesNotFallBackToModuleInsideApp() throws {
        L10n.assertOnMissingLocalizationInApp = false
        defer { L10n.assertOnMissingLocalizationInApp = true }

        let stage = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-l10n-empty-\(UUID().uuidString)")
        let app = stage.appendingPathComponent("Empty.app")
        try FileManager.default.createDirectory(
            at: app.appendingPathComponent("Contents/Resources"), withIntermediateDirectories: true
        )
        let appBundle = try XCTUnwrap(Bundle(url: app))
        let resolved = L10n.resolveStringsBundle(main: appBundle)
        XCTAssertEqual(resolved.bundleURL, appBundle.bundleURL)

        L10n.bundle = resolved
        L10n.locale = Locale(identifier: "fr_FR")
        XCTAssertNotEqual(L10n.text("DecisionAction.keep.label"), "Conserver")

        try? FileManager.default.removeItem(at: stage)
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

    private func declaredProductLanguages() -> [String] {
        AppLanguage.shippedLanguages.map(\.languageCode)
    }

    private func discoverPluralKeys(in strings: [String: Any]) throws -> [String] {
        strings.compactMap { key, value -> String? in
            guard let entry = value as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any] else { return nil }
            for (_, loc) in localizations {
                if pluralRule(in: loc) != nil { return key }
            }
            return nil
        }.sorted()
    }

    private func pluralRule(in localization: Any?) -> [String: Any]? {
        guard let loc = localization as? [String: Any] else { return nil }
        if let plural = (loc["variations"] as? [String: Any])?["plural"] as? [String: Any] {
            return plural
        }
        if let subs = loc["substitutions"] as? [String: Any] {
            for (_, sub) in subs {
                guard let subDict = sub as? [String: Any],
                      let plural = (subDict["variations"] as? [String: Any])?["plural"] as? [String: Any]
                else { continue }
                return plural
            }
        }
        return nil
    }

    private func localizedSample(in localization: Any?) -> String {
        guard let loc = localization as? [String: Any] else { return "" }
        if let unit = loc["stringUnit"] as? [String: Any],
           let value = unit["value"] as? String { return value }
        if let plural = pluralRule(in: loc),
           let other = plural["other"] as? [String: Any],
           let unit = other["stringUnit"] as? [String: Any],
           let value = unit["value"] as? String { return value }
        if let subs = loc["substitutions"] as? [String: Any],
           let count = subs["count"] as? [String: Any],
           let plural = (count["variations"] as? [String: Any])?["plural"] as? [String: Any],
           let other = plural["other"] as? [String: Any],
           let unit = other["stringUnit"] as? [String: Any],
           let value = unit["value"] as? String { return value }
        return ""
    }

    private func keysReferencedInSource() throws -> Set<String> {
        let repo = repositoryRoot()
        let appRoot = repo.appendingPathComponent("Sources/MediaHubCulling")
        var keys = Set(try collectKeys(under: appRoot))
        keys.formUnion(try collectKeys(under: appRoot, pattern: #"L10n\.text\("([^"]+)""#))
        keys.formUnion(DecisionChoice.allCases.map(\.localizationKey))
        keys.formUnion(CapturePairCopyKey.allCases.map(\.catalogKey))
        keys.insert(FilterCriteria.starsLocalizationKey(.unrated))
        keys.insert(FilterCriteria.starsLocalizationKey(.review))
        keys.insert(FilterCriteria.starsLocalizationKey(.atLeast(1)))
        keys.insert(FilterCriteria.starsLocalizationKey(.atLeast(2)))
        keys.formUnion(ContentWeakMatchCopyKey.allCases.map(\.catalogKey))
        keys.formUnion(HEICNoteRefusal.Code.allCases.map(\.localizationKey))
        keys.formUnion(KeywordWriteFailureKind.allCases.map(\.localizationKey))
        keys.insert("KeywordWriteFailure.unknown")
        keys.formUnion(SemanticModelImportStep.allCases.map(\.localizationKey))
        keys.formUnion(SemanticModelNotice.allCases.map(\.localizationKey))
        keys.insert(DiscoveryFailureReason.ratingResumeFailed.localizationKey!)
        return keys
    }

    private func collectKeys(under directory: URL, pattern: String = #"L10n\.(text|plural)\(\s*"([^"]+)""#) throws -> [String] {
        var found: [String] = []
        let enumerator = FileManager.default.enumerator(
            at: directory, includingPropertiesForKeys: nil
        )!
        let photoCountKey = "Format.photoCount"
        for case let file as URL in enumerator {
            guard file.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            if text.contains("L10n.photoCount") || text.contains(photoCountKey) {
                found.append(photoCountKey)
            }
            let regex = try NSRegularExpression(pattern: pattern)
            let range = NSRange(text.startIndex..., in: text)
            regex.enumerateMatches(in: text, range: range) { match, _, _ in
                guard let match, match.numberOfRanges >= 2,
                      let keyRange = Range(match.range(at: match.numberOfRanges - 1), in: text) else { return }
                found.append(String(text[keyRange]))
            }
        }
        return found
    }

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}