import Foundation

// Mots-clés de fichier : valeurs brutes, normalisation, consolidation et états
// de lecture. Fonctions pures : aucun accès fichier ni base
// (`specs/003-photo-keywords/contracts/lecture-mots-cles.md`).

/// D'où vient un fichier lu : l'image elle-même ou un sidecar XMP.
public enum KeywordContainer: String, Sendable, Equatable, CaseIterable {
    case image
    case sidecar
}

/// Champ d'origine d'une valeur brute (`contracts/lecture-mots-cles.md`, section 1).
public enum KeywordField: String, Sendable, Equatable, CaseIterable {
    case dcSubject = "dc:subject"
    case hierarchicalSubject = "lr:hierarchicalSubject"
    case digiKamTagsList = "digiKam:TagsList"
    case microsoftLastKeyword = "MicrosoftPhoto:LastKeywordXMP"
    case iptcKeywords = "iptc:Keywords"

    /// Séparateur d'un chemin dans ce champ ; `nil` : champ à plat, jamais découpé.
    public var pathSeparator: Character? {
        switch self {
        case .hierarchicalSubject: return "|"
        case .digiKamTagsList, .microsoftLastKeyword: return "/"
        case .dcSubject, .iptcKeywords: return nil
        }
    }
}

/// Une valeur telle qu'elle a été lue dans un champ (`src_keyword`).
public struct RawKeyword: Sendable, Equatable {
    public var container: KeywordContainer
    public var field: KeywordField
    /// Rang dans le champ.
    public var ord: Int
    public var value: String

    public init(container: KeywordContainer, field: KeywordField, ord: Int, value: String) {
        self.container = container
        self.field = field
        self.ord = ord
        self.value = value
    }
}

/// Sources qui portent un mot-clé : l'image, le sidecar, ou les deux.
public struct KeywordSources: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let image = KeywordSources(rawValue: 1)
    public static let sidecar = KeywordSources(rawValue: 2)
    public static let both: KeywordSources = [.image, .sidecar]

    public init(container: KeywordContainer) {
        self = container == .image ? .image : .sidecar
    }

    /// Provenance en toutes lettres : jamais portée par la couleur seule.
    public var text: String {
        switch self {
        case .image: return "image"
        case .sidecar: return "sidecar"
        case .both: return "image et sidecar"
        default: return ""
        }
    }
}

// MARK: - Normalisation

public enum KeywordNormalization {
    /// Séparateur de composantes dans une clé (U+001F), retiré des valeurs lues.
    public static let componentSeparator = "\u{1F}"

    /// Contrôles retirés (la tabulation et les retours à la ligne deviennent des
    /// espaces), espaces extérieurs retirés, espaces internes réduits à un,
    /// forme NFC. Ne touche ni à la casse ni aux accents.
    public static func clean(_ value: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in value.unicodeScalars {
            if scalar.properties.generalCategory == .control {
                if scalar == "\t" || scalar == "\n" || scalar == "\r" { scalars.append(" ") }
            } else {
                scalars.append(scalar)
            }
        }
        let words = String(scalars)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        return words.joined(separator: " ").precomposedStringWithCanonicalMapping
    }

    /// Forme de comparaison d'une composante : NFC, minuscules. Les accents sont conservés.
    public static func comparisonForm(_ component: String) -> String {
        clean(component).lowercased().precomposedStringWithCanonicalMapping
    }

    public static func key(of components: [String]) -> String {
        components.map(comparisonForm).joined(separator: componentSeparator)
    }

    /// Composantes d'une valeur brute, ou `nil` si elle est invalide (valeur
    /// vide, ou composante vide : `Lieux||Architecture`). Un champ à plat
    /// (`separator == nil`) donne toujours une seule composante, même si la
    /// valeur contient `/` ou `|`.
    public static func components(of rawValue: String, separator: Character?) -> [String]? {
        // Les contrôles sont traités avant le découpage : U+001F ne peut pas
        // fabriquer une fausse séparation.
        var scalars = String.UnicodeScalarView()
        for scalar in rawValue.unicodeScalars {
            if scalar.properties.generalCategory == .control {
                if scalar == "\t" || scalar == "\n" || scalar == "\r" { scalars.append(" ") }
            } else {
                scalars.append(scalar)
            }
        }
        let withoutControls = String(scalars)
        let pieces: [String]
        if let separator {
            pieces = withoutControls.split(separator: separator, omittingEmptySubsequences: false).map(String.init)
        } else {
            pieces = [withoutControls]
        }
        let cleaned = pieces.map(clean)
        guard !cleaned.isEmpty, cleaned.allSatisfy({ !$0.isEmpty }) else { return nil }
        return cleaned
    }
}

// MARK: - Consolidation

/// Un chemin de la photo après consolidation (une ligne de `src_tag`).
public struct ConsolidatedKeyword: Sendable, Equatable, Identifiable {
    public var pathKey: String
    /// Composantes telles qu'écrites dans le fichier (NFC).
    public var components: [String]
    /// `true` : chemin lu dans un champ ; `false` : ancêtre d'un chemin lu.
    public var assigned: Bool
    public var sources: KeywordSources

    public var id: String { pathKey }
    public var depth: Int { components.count }
    /// « Lieux › Architecture ».
    public var displayText: String { components.joined(separator: " › ") }

    public init(pathKey: String, components: [String], assigned: Bool, sources: KeywordSources) {
        self.pathKey = pathKey
        self.components = components
        self.assigned = assigned
        self.sources = sources
    }
}

public struct KeywordConsolidation: Sendable, Equatable {
    /// Chemins lus et ancêtres, triés par clé.
    public var tags: [ConsolidatedKeyword]
    /// Valeurs ignorées : vides, ou à composante vide.
    public var anomalies: Int

    /// Les chemins lus, sans les ancêtres : ce que la photo « porte ».
    public var assigned: [ConsolidatedKeyword] { tags.filter(\.assigned) }
}

public enum KeywordConsolidator {
    private struct Group {
        var components: [String]
        var variants: [[String]: Int] = [:]
        var sources: KeywordSources = []
        var fromHierarchicalField = false
        var fromFlatField = false
    }

    /// Réunit les valeurs brutes de l'image et du sidecar retenu d'une photo
    /// (`contracts/lecture-mots-cles.md`, section 6) : chemins identiques
    /// fusionnés avec toutes leurs sources, mot-clé plat absorbé seulement par
    /// **un seul** chemin qui finit par ce nom, ancêtres ajoutés.
    public static func consolidate(_ raws: [RawKeyword]) -> KeywordConsolidation {
        var groups: [String: Group] = [:]
        var anomalies = 0

        for raw in raws {
            guard let components = KeywordNormalization.components(
                of: raw.value, separator: raw.field.pathSeparator
            ) else {
                anomalies += 1
                continue
            }
            let key = KeywordNormalization.key(of: components)
            var group = groups[key] ?? Group(components: components)
            group.variants[components, default: 0] += 1
            group.sources.formUnion(KeywordSources(container: raw.container))
            if raw.field.pathSeparator == nil { group.fromFlatField = true } else { group.fromHierarchicalField = true }
            groups[key] = group
        }

        // Mot-clé plat : absorbé seulement si un seul chemin de deux composantes
        // ou plus finit par ce nom. Un chemin d'une composante issu d'un champ
        // hiérarchique a la même clé que le mot-clé plat : déjà fusionné ci-dessus.
        let deepKeysByLast: [String: [String]] = Dictionary(
            grouping: groups.filter { $0.value.components.count >= 2 }.map(\.key),
            by: { key in KeywordNormalization.comparisonForm(groups[key]!.components.last!) }
        )
        for (key, group) in groups where group.components.count == 1 && !group.fromHierarchicalField {
            let candidates = deepKeysByLast[KeywordNormalization.comparisonForm(group.components[0])] ?? []
            guard candidates.count == 1, let target = candidates.first else { continue }
            groups[target]?.sources.formUnion(group.sources)
            groups[key] = nil
        }

        // Orthographe de la photo : la plus fréquente, puis l'ordre binaire.
        var chosen: [String: [String]] = [:]
        for (key, group) in groups { chosen[key] = preferred(group.variants) }

        var result: [String: ConsolidatedKeyword] = [:]
        for (key, group) in groups {
            result[key] = ConsolidatedKeyword(
                pathKey: key, components: chosen[key]!, assigned: true, sources: group.sources
            )
        }

        // Ancêtres : un préfixe strict de chaque chemin lu.
        var ancestorVariants: [String: [[String]: Int]] = [:]
        var ancestorSources: [String: KeywordSources] = [:]
        for (_, tag) in result {
            for length in 1..<max(tag.components.count, 1) {
                let prefix = Array(tag.components.prefix(length))
                let key = KeywordNormalization.key(of: prefix)
                ancestorVariants[key, default: [:]][prefix, default: 0] += 1
                ancestorSources[key, default: []].formUnion(tag.sources)
            }
        }
        for (key, variants) in ancestorVariants where result[key] == nil {
            result[key] = ConsolidatedKeyword(
                pathKey: key, components: preferred(variants), assigned: false,
                sources: ancestorSources[key] ?? []
            )
        }

        return KeywordConsolidation(tags: result.values.sorted { $0.pathKey < $1.pathKey }, anomalies: anomalies)
    }

    /// Variante la plus fréquente ; à égalité, la plus petite en comparaison
    /// binaire des octets UTF-8 (la majuscule initiale passe avant la minuscule).
    static func preferred(_ variants: [[String]: Int]) -> [String] {
        func binary(_ components: [String]) -> String.UTF8View {
            components.joined(separator: KeywordNormalization.componentSeparator).utf8
        }
        return variants.min { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return binary(lhs.key).lexicographicallyPrecedes(binary(rhs.key))
        }!.key
    }
}
