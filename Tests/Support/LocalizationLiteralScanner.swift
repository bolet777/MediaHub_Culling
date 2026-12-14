import Foundation

/// Cliquet slice 052 — littéraux dans l'UI (structurel, indépendant de la langue) + retours de libellés (heuristique FR).
public enum LocalizationLiteralScanner {
    private static let frenchHint = try! NSRegularExpression(
        pattern: #"[àâäéèêëïîôùûüçœæÀÂÄÉÈÊËÏÎÔÙÛÜÇŒÆ]"#,
        options: []
    )
    private static let frenchWord = try! NSRegularExpression(
        pattern:
            #"\b(le|la|les|des|de|du|une|un|pour|dans|avec|sans|sur|est|pas|plus|et|ou|nom|seul|zone|image|fichier|dossier|photo|photos|étoile|étoiles|note|notes|décision|conserver|rejet|rejetée|bibliothèque|mot-clé|collection|erreur|aucune|aucun|vous|votre|afficher|retirer|enregistrer|supprimer|annuler|créer|modifier|ouvrir|fermer|chargement|recherche|personnes|période|relocalisation|comparaison|format|structure|vérification|accès|lecture|écrit|écrite|sidecar|hiérarchie|visage)\b"#,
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

    private static let structuralCallEnd = try! NSRegularExpression(
        pattern:
            #"(?:Button|Text|Label|Toggle|Section|Picker|Menu|TextField|SecureField|Link|DisclosureGroup|GroupBox|LabeledContent|Stepper|ProgressView)\s*\(\s*$"#,
        options: [.caseInsensitive]
    )

    private static let structuralModifierEnd = try! NSRegularExpression(
        pattern:
            #"\.(help|accessibilityLabel|accessibilityHint|accessibilityValue|navigationTitle)\s*\(\s*$"#,
        options: []
    )

    private static let structuralAssignmentEnd = try! NSRegularExpression(
        pattern:
            #"(?:\.|\b)(?:prompt|message|title|messageText|informativeText|placeholderString|toolTip|stringValue)\s*=\s*$"#,
        options: [.caseInsensitive]
    )

    private static let structuralAccessibilitySetter = try! NSRegularExpression(
        pattern: #"setAccessibilityLabel\s*\(\s*$"#,
        options: []
    )

    private static let technicalContexts = [
        try! NSRegularExpression(pattern: #"\.accessibilityIdentifier\s*\("#, options: []),
        try! NSRegularExpression(pattern: #"LayoutMarker\s*\([^)]*name:\s*"#, options: []),
        try! NSRegularExpression(pattern: #"NSLocalizedString\s*\("#, options: []),
        try! NSRegularExpression(pattern: #"#"[A-Za-z0-9._-]+""#, options: []),
        try! NSRegularExpression(pattern: #"(systemImage|systemName)\s*:\s*$"#, options: []),
    ]

    /// Nombre de littéraux à risque (structurel ou libellé FR hors exemptions).
    public static func visibleLiteralCount(inFile text: String, path: String, exempt: Bool) -> Int {
        violations(inFile: text, path: path, exempt: exempt).count
    }

    /// Détail des littéraux signalés : `fichier:relative:extrait`.
    public static func violations(inFile text: String, path: String, exempt: Bool) -> [String] {
        if exempt { return [] }
        let stripped = stripComments(from: text)
        let ns = stripped as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        var results: [String] = []
        stringLiteral.enumerateMatches(in: stripped, options: [], range: fullRange) { match, _, _ in
            guard let match, match.numberOfRanges >= 2 else { return }
            let contentRange = match.range(at: 1)
            let literal = ns.substring(with: contentRange)
            guard shouldConsiderLiteral(literal, in: stripped, contentRange: contentRange, ns: ns) else { return }
            let line = stripped.lineNumber(at: contentRange.location)
            let preview = literal.count > 40 ? String(literal.prefix(40)) + "…" : literal
            results.append("\(path):\(line): «\(preview)»")
        }
        return results
    }

    /// Ancien compteur lexical seul (mesures historiques).
    public static func frenchLiteralCount(inFile text: String, path: String, exempt: Bool) -> Int {
        visibleLiteralCount(inFile: text, path: path, exempt: exempt)
    }

    public static func countFile(at url: URL, exempt: Bool) throws -> Int {
        let text = try String(contentsOf: url, encoding: .utf8)
        let rel = url.lastPathComponent
        return visibleLiteralCount(inFile: text, path: rel, exempt: exempt)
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
                let text = try String(contentsOf: file, encoding: .utf8)
                let c = visibleLiteralCount(inFile: text, path: rel, exempt: exempt)
                result[rel] = c
            }
        }
        return result
    }

    // MARK: - Helpers

    private static func shouldConsiderLiteral(
        _ literal: String, in source: String, contentRange: NSRange, ns: NSString
    ) -> Bool {
        guard !literal.isEmpty else { return false }
        let contentStart = contentRange.location
        let openingQuote = contentStart - 1
        if isExemptLiteral(literal, in: source, beforeOpeningQuote: openingQuote) { return false }
        if isDirectL10nArgument(in: source, literalStart: contentStart) { return false }
        if isTechnicalContext(in: source, around: contentStart) { return false }
        if isStructuralUIContext(in: source, openingQuoteIndex: openingQuote) { return true }
        return looksLikeFrench(literal) && !isTechnicalIdentifier(literal)
    }

    private static func isExemptLiteral(_ literal: String, in source: String, beforeOpeningQuote: Int) -> Bool {
        if isInterpolationOnlyLiteral(literal) { return true }
        let windowStart = max(0, beforeOpeningQuote - 120)
        let window = (source as NSString).substring(with: NSRange(location: windowStart, length: beforeOpeningQuote - windowStart))
        if window.contains("Text(verbatim:") || window.contains("Text(verbatim :") { return true }
        if window.contains("verbatim:") && window.range(of: #"Text\s*\(\s*verbatim\s*:"#, options: .regularExpression) != nil {
            return true
        }
        return false
    }

    private static func isInterpolationOnlyLiteral(_ literal: String) -> Bool {
        let trimmed = literal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("\\(") else { return false }
        var without = trimmed.replacingOccurrences(of: #"\\\([^)]*\)"#, with: "", options: .regularExpression)
        without = without.trimmingCharacters(in: .whitespacesAndNewlines)
        if without.isEmpty { return true }
        // Séparateurs entre segments dynamiques (ex. `\(label) : \(value)`).
        let separators = CharacterSet(charactersIn: " :·|,.-–—")
        return without.unicodeScalars.allSatisfy { separators.contains($0) }
    }

    private static func isStructuralUIContext(in source: String, openingQuoteIndex: Int) -> Bool {
        let windowStart = max(0, openingQuoteIndex - 280)
        let window = (source as NSString).substring(with: NSRange(location: windowStart, length: openingQuoteIndex - windowStart))
        let range = NSRange(window.startIndex..., in: window)
        if structuralCallEnd.firstMatch(in: window, range: range) != nil { return true }
        if structuralModifierEnd.firstMatch(in: window, range: range) != nil { return true }
        if structuralAssignmentEnd.firstMatch(in: window, range: range) != nil { return true }
        if structuralAccessibilitySetter.firstMatch(in: window, range: range) != nil { return true }
        return false
    }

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
        let frenchWordHits = frenchWordHitCount(in: unescaped)
        guard frenchWordHits > 0 else { return false }
        if !unescaped.contains(" ") { return true }
        return unescaped.count > 6 && frenchWordHits >= 2
    }

    private static func frenchWordHitCount(in text: String) -> Int {
        let range = NSRange(text.startIndex..., in: text)
        var hits = 0
        frenchWord.enumerateMatches(in: text, options: [], range: range) { _, _, _ in
            hits += 1
        }
        return hits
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
        return false
    }
}

private extension String {
    func lineNumber(at utf16Offset: Int) -> Int {
        let head = (self as NSString).substring(to: min(utf16Offset, (self as NSString).length))
        return head.split(separator: "\n", omittingEmptySubsequences: false).count
    }
}