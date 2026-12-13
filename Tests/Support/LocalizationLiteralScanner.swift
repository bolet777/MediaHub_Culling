import Foundation

/// Heuristique slice 050 — littéraux français dans les sources (hors commentaires).
public enum LocalizationLiteralScanner {
    private static let frenchHint = try! NSRegularExpression(
        pattern: #"[àâäéèêëïîôùûüçœæÀÂÄÉÈÊËÏÎÔÙÛÜÇŒÆ]"#,
        options: []
    )
    private static let frenchWord = try! NSRegularExpression(
        pattern:
            #"\b(le|la|les|des|une|un|pour|dans|avec|sans|photo|photos|étoile|étoiles|note|notes|décision|conserver|rejet|rejetée|fichier|bibliothèque|mot-clé|collection|erreur|aucune|aucun|vous|votre|afficher|retirer|enregistrer|supprimer|annuler|créer|modifier|ouvrir|fermer|chargement|recherche|personnes|période|relocalisation|comparaison|format|structure|vérification|accès|lecture|écrit|écrite|sidecar|hiérarchie)\b"#,
        options: [.caseInsensitive]
    )

    private static let stringLiteral = try! NSRegularExpression(
        pattern: #""((?:[^"\\]|\\.)*)""#,
        options: []
    )

    private static let l10nCall = try! NSRegularExpression(
        pattern: #"L10n\.(text|plural|photoCount)\s*\("#,
        options: []
    )

    private static let technicalContexts = [
        try! NSRegularExpression(pattern: #"\.accessibilityIdentifier\s*\("#, options: []),
        try! NSRegularExpression(pattern: #"LayoutMarker\s*\([^)]*name:\s*"#, options: []),
        try! NSRegularExpression(pattern: #"NSLocalizedString\s*\("#, options: []),
        try! NSRegularExpression(pattern: #"#"[A-Za-z0-9._-]+""#, options: []),
    ]

    /// Compte les occurrences de littéraux français (une même chaîne peut compter plusieurs fois si répétée).
    public static func frenchLiteralCount(inFile text: String, path: String, exempt: Bool) -> Int {
        if exempt { return 0 }
        let stripped = stripComments(from: text)
        let ns = stripped as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        var count = 0
        stringLiteral.enumerateMatches(in: stripped, options: [], range: fullRange) { match, _, _ in
            guard let match, match.numberOfRanges >= 2 else { return }
            let literalRange = match.range(at: 1)
            let literal = ns.substring(with: literalRange)
            guard looksLikeFrench(literal), !isTechnicalIdentifier(literal) else { return }
            let literalAbsStart = literalRange.location
            if isDirectL10nArgument(in: stripped, literalStart: literalAbsStart) { return }
            if isTechnicalContext(in: stripped, around: literalRange.location) { return }
            count += 1
        }
        return count
    }

    public static func countFile(at url: URL, exempt: Bool) throws -> Int {
        let text = try String(contentsOf: url, encoding: .utf8)
        return frenchLiteralCount(inFile: text, path: url.path, exempt: exempt)
    }

    public static func scanRoots(_ roots: [URL], repoRoot: URL, exemptFiles: Set<String>) throws -> [String: Int] {
        var result: [String: Int] = [:]
        for root in roots {
            guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
                continue
            }
            for case let file as URL in enumerator {
                guard file.pathExtension == "swift" else { continue }
                let rel = file.path.replacingOccurrences(of: repoRoot.path + "/", with: "")
                let exempt = exemptFiles.contains(rel)
                let c = try countFile(at: file, exempt: exempt)
                result[rel] = c
            }
        }
        return result
    }

    // MARK: - Helpers

    private static func stripComments(from source: String) -> String {
        var out = ""
        out.reserveCapacity(source.count)
        let scalars = Array(source.unicodeScalars)
        var i = 0
        while i < scalars.count {
            if i + 1 < scalars.count, scalars[i] == "/", scalars[i + 1] == "/" {
                i += 2
                while i < scalars.count, scalars[i] != "\n" { i += 1 }
                continue
            }
            if i + 1 < scalars.count, scalars[i] == "/", scalars[i + 1] == "*" {
                i += 2
                while i + 1 < scalars.count {
                    if scalars[i] == "*", scalars[i + 1] == "/" { i += 2; break }
                    i += 1
                }
                continue
            }
            out.unicodeScalars.append(scalars[i])
            i += 1
        }
        return out
    }

    private static func looksLikeFrench(_ literal: String) -> Bool {
        guard literal.count >= 2 else { return false }
        let unescaped = literal
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\n", with: "\n")
        let range = NSRange(unescaped.startIndex..., in: unescaped)
        if frenchHint.firstMatch(in: unescaped, range: range) != nil { return true }
        return frenchWord.firstMatch(in: unescaped, range: range) != nil
    }

    private static func isTechnicalIdentifier(_ literal: String) -> Bool {
        if literal.isEmpty { return true }
        if literal.hasPrefix("DecisionCommandID") || literal.hasPrefix("decision-") { return true }
        if literal.contains("\\("), frenchHint.firstMatch(in: literal, range: NSRange(literal.startIndex..., in: literal)) == nil {
            return true
        }
        if literal.contains(" ") || literal.contains("«") { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-:")
        return literal.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func isDirectL10nArgument(in source: String, literalStart: Int) -> Bool {
        let windowStart = max(0, literalStart - 120)
        let window = (source as NSString).substring(with: NSRange(location: windowStart, length: literalStart - windowStart))
        return l10nCall.firstMatch(in: window, range: NSRange(window.startIndex..., in: window)) != nil
            || window.contains("localizationKey")
            || window.hasSuffix("catalogKey)")
    }

    private static func isTechnicalContext(in source: String, around location: Int) -> Bool {
        let windowStart = max(0, location - 80)
        let window = (source as NSString).substring(
            with: NSRange(location: windowStart, length: min(160, source.utf16.count - windowStart))
        )
        for regex in technicalContexts {
            if regex.firstMatch(in: window, range: NSRange(window.startIndex..., in: window)) != nil {
                return true
            }
        }
        if window.contains(".accessibilityIdentifier(") { return true }
        if window.contains("String(format:") { return true }
        if window.contains("String(format :") { return true }
        if window.contains("localizedDescription") { return true }
        if window.contains("rawValue") && window.contains("CaseIterable") { return false }
        return false
    }
}