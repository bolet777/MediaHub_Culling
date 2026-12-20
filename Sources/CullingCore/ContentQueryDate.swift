import Foundation

// Slice 097 : la date d'une requête par contenu (`specs/097-dates-dans-la-recherche/spec.md`, « Grammaire »).
// Type pur : ni base, ni fichier, ni `Calendar`, ni fuseau ; l'année en cours est donnée par l'appelant.
// Les mots reconnus (« entre », « après », « until »…) sont du vocabulaire de **saisie**, jamais affiché. Ils sont
// rangés sous leur forme lue (minuscules, sans accents) : le cliquet de la slice 052 n'y voit aucun libellé.

/// Lit une date en années dans le texte d'une recherche par contenu. Ce que la grammaire ne nomme pas reste du texte.
public enum ContentQueryDate {
    /// Forme reconnue (E1 à E8, N1 et N2 de la spec).
    public enum Form: String, Sendable {
        case between, fromTo, span, inYear, before, after, since, until, year
    }

    public struct Reading: Equatable, Sendable {
        /// Le texte à envoyer au modèle : sans la date reconnue, sans guillemets.
        public let text: String
        public let range: CaptureDayRange?
        public let form: Form?

        public init(text: String, range: CaptureDayRange?, form: Form?) {
            self.text = text
            self.range = range
            self.form = form
        }
    }

    /// Une forme nue n'est une date qu'entre cette année et l'année en cours.
    public static let firstBareYear = 1900

    public static func read(_ query: String, currentYear: Int) -> Reading {
        let tokens = QueryToken.split(query)
        let hasQuotes = query.contains { QueryToken.quoteClosing[$0] != nil || QueryToken.closings.contains($0) }
        let unquoted = hasQuotes ? tokens.map(\.original).joined(separator: " ") : query
        let matches = QueryDateScanner(tokens: tokens, currentYear: currentYear).matches()
        let explicit = matches.filter { $0.form != .year }
        let chosen: QueryDateMatch?
        switch explicit.count {
        case 1: chosen = explicit[0]
        case 0: chosen = matches.count == 1 ? matches[0] : nil
        default: chosen = nil
        }
        guard let chosen else { return Reading(text: unquoted, range: nil, form: nil) }
        let rest = tokens.indices.filter { !chosen.tokens.contains($0) }.map { tokens[$0].original }
        let text = rest.joined(separator: " ").trimmingCharacters(in: QueryToken.restTrimmed)
        return Reading(text: text, range: chosen.range, form: chosen.form)
    }
}

/// Un mot de la requête : tel que saisi, et sa clé de lecture (minuscules, sans accents, apostrophe et tiret uniques,
/// sans ponctuation en bord). Un mot entre guillemets n'est jamais lu.
struct QueryToken {
    let original: String
    let key: String
    let quoted: Bool

    static let quoteClosing: [Character: Character] = ["\"": "\"", "«": "»", "“": "”"]
    static let closings: Set<Character> = ["»", "”"]
    static let restTrimmed = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:.!?-–—"))
    private static let edgePunctuation = CharacterSet(charactersIn: ",;:.!?()[]")

    /// Découpe aux espaces ; retire les guillemets, dont le contenu reste. Un guillemet non fermé court jusqu'au
    /// bout du texte.
    static func split(_ query: String) -> [QueryToken] {
        var tokens: [QueryToken] = []
        var current = "", currentQuoted = false
        var closing: Character?
        func flush() {
            if !current.isEmpty { tokens.append(QueryToken(original: current, quoted: currentQuoted)) }
            current = ""
            currentQuoted = false
        }
        for character in query {
            if let expected = closing, character == expected {
                closing = nil
            } else if closing == nil, let expected = quoteClosing[character] {
                closing = expected
            } else if closing == nil, closings.contains(character) {
                continue
            } else if character.isWhitespace {
                flush()
            } else {
                current.append(character)
                if closing != nil { currentQuoted = true }
            }
        }
        flush()
        return tokens
    }

    init(original: String, quoted: Bool) {
        self.original = original
        self.quoted = quoted
        let folded = original
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
        key = folded.trimmingCharacters(in: Self.edgePunctuation)
    }

    /// Exactement quatre chiffres ASCII.
    static func year(_ text: Substring) -> Int? {
        guard text.count == 4, text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(text)
    }
}

struct QueryDateMatch {
    let tokens: Range<Int>
    let range: CaptureDayRange
    let form: ContentQueryDate.Form
}

/// Parcours de gauche à droite, la forme la plus longue d'abord (R7). Une forme explicite aux années impossibles
/// reste du texte, ses mots compris : rien n'en est relu comme forme nue.
struct QueryDateScanner {
    /// Nombre de mots lus, et la date s'ils en forment une valide.
    typealias Step = (length: Int, match: QueryDateMatch?)

    let tokens: [QueryToken]
    let currentYear: Int

    private static let pairs: [(first: Set<String>, second: Set<String>, form: ContentQueryDate.Form)] = [
        (["entre", "between"], ["et", "and"], .between),
        (["de", "from"], ["a", "to"], .fromTo),
    ]
    private static let prefixes: [(words: Set<String>, form: ContentQueryDate.Form)] = [
        (["en", "in"], .inYear),
        (["avant", "before"], .before),
        (["apres", "after"], .after),
        (["depuis", "since"], .since),
        (["jusqu'a", "jusqu'en", "until"], .until),
    ]
    private static let bareLinks: Set<String> = ["de", "of"]

    func matches() -> [QueryDateMatch] {
        var found: [QueryDateMatch] = []
        var index = tokens.startIndex
        while index < tokens.endIndex {
            if let step = explicit(at: index) ?? bare(at: index) {
                if let match = step.match { found.append(match) }
                index += step.length
            } else {
                index += 1
            }
        }
        return found
    }

    private func key(_ index: Int) -> String? {
        guard tokens.indices.contains(index), !tokens[index].quoted else { return nil }
        return tokens[index].key
    }

    private func year(_ index: Int) -> Int? { key(index).flatMap { QueryToken.year(Substring($0)) } }

    /// Longueur lue et date, `nil` si les années sont impossibles.
    private func explicit(at index: Int) -> Step? {
        if let word = key(index), let first = year(index + 1), let link = key(index + 2), let last = year(index + 3),
           let pair = Self.pairs.first(where: { $0.first.contains(word) && $0.second.contains(link) }) {
            return (4, match(index, 4, Self.years(first, last), pair.form))
        }
        if let first = year(index), key(index + 1) == "-", let last = year(index + 2) {
            return (3, match(index, 3, Self.years(first, last), .span))
        }
        if let word = key(index), let value = year(index + 1),
           let prefix = Self.prefixes.first(where: { $0.words.contains(word) }) {
            return (2, match(index, 2, Self.range(prefix.form, value), prefix.form))
        }
        if let word = key(index), word.filter({ $0 == "-" }).count == 1 {
            let parts = word.split(separator: "-", omittingEmptySubsequences: false)
            switch (QueryToken.year(parts[0]), QueryToken.year(parts[1]), parts[0].isEmpty, parts[1].isEmpty) {
            case let (first?, last?, _, _): return (1, match(index, 1, Self.years(first, last), .span))
            case let (nil, last?, true, _): return (1, match(index, 1, Self.range(.until, last), .until))
            case let (first?, nil, _, true): return (1, match(index, 1, Self.range(.since, first), .since))
            default: return nil
            }
        }
        return nil
    }

    /// N1 et N2 : une année seule, ou précédée de « de », « of », « d' ».
    private func bare(at index: Int) -> Step? {
        if let word = key(index), Self.bareLinks.contains(word), let value = year(index + 1) {
            return (2, match(index, 2, eligible(value), .year))
        }
        guard let word = key(index) else { return nil }
        let digits = word.hasPrefix("d'") ? word.dropFirst(2) : Substring(word)
        guard let value = QueryToken.year(digits) else { return nil }
        return (1, match(index, 1, eligible(value), .year))
    }

    private func eligible(_ value: Int) -> CaptureDayRange? {
        value >= ContentQueryDate.firstBareYear && value <= currentYear ? Self.years(value, value) : nil
    }

    private func match(
        _ index: Int, _ length: Int, _ range: CaptureDayRange?, _ form: ContentQueryDate.Form
    ) -> QueryDateMatch? {
        range.map { QueryDateMatch(tokens: index ..< index + length, range: $0, form: form) }
    }

    /// Du 1er janvier de la plus petite année au 31 décembre de la plus grande.
    private static func years(_ first: Int, _ last: Int) -> CaptureDayRange? {
        guard let from = CaptureDay(year: min(first, last), month: 1, day: 1),
              let to = CaptureDay(year: max(first, last), month: 12, day: 31) else { return nil }
        return CaptureDayRange(from, to)
    }

    private static func range(_ form: ContentQueryDate.Form, _ value: Int) -> CaptureDayRange? {
        guard CaptureDay.years.contains(value) else { return nil }
        switch form {
        case .before: return CaptureDay(year: value - 1, month: 12, day: 31).map { CaptureDayRange(.earliest, $0) }
        case .after: return CaptureDay(year: value + 1, month: 1, day: 1).map { CaptureDayRange($0, .latest) }
        case .since: return CaptureDay(year: value, month: 1, day: 1).map { CaptureDayRange($0, .latest) }
        case .until: return CaptureDay(year: value, month: 12, day: 31).map { CaptureDayRange(.earliest, $0) }
        default: return years(value, value)
        }
    }
}
