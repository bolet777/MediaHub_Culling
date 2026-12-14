import CullingCore
import Foundation
import XCTest

@testable import MediaHubCulling

/// Chaque clé du catalogue doit se rendre sans laisser de spécificateurs `printf` visibles.
final class LocalizationCatalogSpecifierTests: XCTestCase {
    func testRenderedStringsHaveNoUnresolvedFormatSpecifiers() throws {
        AppLocale.useFrenchForTests()
        L10n.resetForTests()
        defer { L10n.resetForTests() }

        let strings = try catalogStrings()
        let declared = declaredProductLanguages()
        let unresolved = try NSRegularExpression(pattern: #"(?:%%|%@|%lld|%d|%1\$|%#@)"#)

        for key in strings.keys.sorted() {
            guard let value = strings[key], let entry = value as? [String: Any] else { continue }
            for lang in declared {
                autoreleasepool {
                    L10n.locale = Locale(identifier: lang == "fr" ? "fr_FR" : "en_US")
                    let samples = renderedSamples(key: key, entry: entry, lang: lang)
                    for text in samples where !text.isEmpty {
                        let range = NSRange(text.startIndex..., in: text)
                        if unresolved.firstMatch(in: text, range: range) != nil {
                            XCTFail("\(key) [\(lang)] spécificateur non résolu dans : \(text)")
                        }
                    }
                }
            }
        }
    }

    private func renderedSamples(key: String, entry: [String: Any], lang: String) -> [String] {
        guard let localizations = entry["localizations"] as? [String: Any],
              let loc = localizations[lang] as? [String: Any] else {
            return [L10n.text(key)]
        }

        switch renderKind(key: key, localization: loc) {
        case .photoCount:
            return [0, 1, 2, 5, 1_000].map { L10n.photoCount($0) }
        case .topLevelPlural:
            return [0, 1, 2, 5, 1_000].map { L10n.plural(key, count: $0) }
        case let .substitutionPlural(maxIndex):
            return [0, 1, 2, 5, 1_000].map { count in
                let trailing = trailingSubstitutionArguments(maxIndex: maxIndex, count: count, localization: loc)
                return applyPlural(key: key, count: count, trailing: trailing)
            }
        case .plain:
            let format = localizedSample(in: loc)
            let args = examplePrintfArguments(forFormat: format)
            if args.isEmpty { return [L10n.text(key)] }
            return [L10n.text(key, arguments: args)]
        }
    }

    private enum RenderKind {
        case photoCount
        case topLevelPlural
        case substitutionPlural(maxIndex: Int)
        case plain
    }

    private func renderKind(key: String, localization: [String: Any]) -> RenderKind {
        if key == "Format.photoCount" { return .photoCount }
        if hasSubstitutionPlural(localization) {
            return .substitutionPlural(maxIndex: maxPositionalArgumentIndex(in: localization))
        }
        if (localization["variations"] as? [String: Any])?["plural"] != nil {
            return .topLevelPlural
        }
        return .plain
    }

    private func hasSubstitutionPlural(_ localization: [String: Any]) -> Bool {
        if let value = (localization["stringUnit"] as? [String: Any])?["value"] as? String,
           value.contains("%#@") { return true }
        guard let subs = localization["substitutions"] as? [String: Any] else { return false }
        for (_, sub) in subs {
            guard let subDict = sub as? [String: Any],
                  (subDict["variations"] as? [String: Any])?["plural"] != nil else { continue }
            return true
        }
        return false
    }

    private func trailingSubstitutionArguments(maxIndex: Int, count: Int, localization: [String: Any]) -> [CVarArg] {
        guard maxIndex >= 2 else { return [L10n.number(count)] }
        return (2 ... maxIndex).map { position in
            exampleArgument(atPosition: position, count: count, localization: localization)
        }
    }

    private func exampleArgument(atPosition position: Int, count: Int, localization: [String: Any]) -> CVarArg {
        if position == 2 { return L10n.number(count) }
        switch positionalSpecifierKind(position: position, in: localization) {
        case .object: return "…" as CVarArg
        case .integer: return L10n.number(max(count, 5))
        }
    }

    private enum PositionalSpecifierKind { case object, integer }

    private func positionalSpecifierKind(position: Int, in localization: [String: Any]) -> PositionalSpecifierKind {
        let pattern = try! NSRegularExpression(pattern: "%\(position)\\$@")
        for fragment in formatStringFragments(in: localization) {
            let range = NSRange(fragment.startIndex..., in: fragment)
            if pattern.firstMatch(in: fragment, range: range) != nil { return .object }
        }
        return .integer
    }

    private func maxPositionalArgumentIndex(in localization: [String: Any]) -> Int {
        let pattern = try! NSRegularExpression(pattern: #"%(\d+)\$"#)
        var max = 1
        for fragment in formatStringFragments(in: localization) {
            let ns = fragment as NSString
            pattern.enumerateMatches(in: fragment, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
                guard let match, match.numberOfRanges > 1 else { return }
                let index = Int(ns.substring(with: match.range(at: 1))) ?? 1
                max = Swift.max(max, index)
            }
        }
        return max
    }

    private func formatStringFragments(in localization: [String: Any]) -> [String] {
        var fragments: [String] = []
        if let value = (localization["stringUnit"] as? [String: Any])?["value"] as? String {
            fragments.append(value)
        }
        if let subs = localization["substitutions"] as? [String: Any] {
            for (_, sub) in subs {
                guard let subDict = sub as? [String: Any],
                      let plural = (subDict["variations"] as? [String: Any])?["plural"] as? [String: Any]
                else { continue }
                for variant in plural.values {
                    guard let variantDict = variant as? [String: Any],
                          let unit = variantDict["stringUnit"] as? [String: Any],
                          let value = unit["value"] as? String else { continue }
                    fragments.append(value)
                }
            }
        }
        if let plural = (localization["variations"] as? [String: Any])?["plural"] as? [String: Any] {
            for variant in plural.values {
                guard let variantDict = variant as? [String: Any],
                      let unit = variantDict["stringUnit"] as? [String: Any],
                      let value = unit["value"] as? String else { continue }
                fragments.append(value)
            }
        }
        return fragments
    }

    private func applyPlural(key: String, count: Int, trailing: [CVarArg]) -> String {
        switch trailing.count {
        case 0: return L10n.plural(key, count: count)
        case 1: return L10n.plural(key, count: count, arguments: trailing[0])
        case 2: return L10n.plural(key, count: count, arguments: trailing[0], trailing[1])
        case 3: return L10n.plural(key, count: count, arguments: trailing[0], trailing[1], trailing[2])
        case 4: return L10n.plural(key, count: count, arguments: trailing[0], trailing[1], trailing[2], trailing[3])
        default:
            XCTFail("\(key) : trop d'arguments de substitution (\(trailing.count))")
            return ""
        }
    }

    private func examplePrintfArguments(forFormat format: String) -> [CVarArg] {
        let pattern = try! NSRegularExpression(pattern: #"%(?:%|lld|@|d|\d+\$[@lldf])"#)
        let ns = format as NSString
        let range = NSRange(location: 0, length: ns.length)
        var args: [CVarArg] = []
        pattern.enumerateMatches(in: format, range: range) { match, _, _ in
            guard let match else { return }
            let token = ns.substring(with: match.range)
            if token == "%%" { return }
            if token == "%@" || token.hasSuffix("$@") {
                args.append("…" as CVarArg)
            } else if token == "%d" || token.hasSuffix("$d") {
                args.append(42 as CVarArg)
            } else {
                args.append(Int64(42) as CVarArg)
            }
        }
        return args
    }

    private func catalogStrings() throws -> [String: Any] {
        let data = try Data(contentsOf: catalogSourceURL())
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return json?["strings"] as? [String: Any] ?? [:]
    }

    private func catalogSourceURL() throws -> URL {
        repositoryRoot()
            .appendingPathComponent("Sources/MediaHubCulling/Resources/Localizable.xcstrings")
    }

    private func declaredProductLanguages() -> [String] {
        AppLanguage.shippedLanguages.map(\.languageCode)
    }

    private func localizedSample(in localization: Any?) -> String {
        guard let loc = localization as? [String: Any] else { return "" }
        if let unit = loc["stringUnit"] as? [String: Any],
           let value = unit["value"] as? String,
           !value.contains("%#@") { return value }
        if let plural = (loc["variations"] as? [String: Any])?["plural"] as? [String: Any],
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

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}

private extension L10n {
    static func text(_ key: String, arguments: [CVarArg]) -> String {
        switch arguments.count {
        case 0: return text(key)
        case 1: return text(key, arguments[0])
        case 2: return text(key, arguments[0], arguments[1])
        case 3: return text(key, arguments[0], arguments[1], arguments[2])
        case 4: return text(key, arguments[0], arguments[1], arguments[2], arguments[3])
        case 5: return text(key, arguments[0], arguments[1], arguments[2], arguments[3], arguments[4])
        case 6: return text(key, arguments[0], arguments[1], arguments[2], arguments[3], arguments[4], arguments[5])
        case 7: return text(key, arguments[0], arguments[1], arguments[2], arguments[3], arguments[4], arguments[5], arguments[6])
        case 8: return text(key, arguments[0], arguments[1], arguments[2], arguments[3], arguments[4], arguments[5], arguments[6], arguments[7])
        default:
            assertionFailure("Trop d'arguments pour \(key)")
            return text(key)
        }
    }
}