import Foundation

/// Nom proposé à la création. `specs/036-mots-cles-inspecteur/data-model.md` : `NomSaisi.cleaned`, `NomSaisi.comparisonKey`.
public struct NomSaisi: Equatable, Sendable {
    public var cleaned: String
    public var comparisonKey: String

    public init(_ raw: String) {
        cleaned = KeywordNormalization.clean(raw)
        comparisonKey = cleaned.isEmpty ? "" : KeywordNormalization.comparisonForm(cleaned)
    }
}

public enum KeywordCoverage: String, Equatable, Sendable {
    case common
    case partial
}

/// `specs/036-mots-cles-inspecteur/data-model.md` : `PresenceMotCle`.
public struct PresenceMotCle: Equatable, Sendable {
    public var pathKey: String
    public var presentCount: Int
    public var targetedCount: Int
    public var coverage: KeywordCoverage

    public init(pathKey: String, presentCount: Int, targetedCount: Int) {
        self.pathKey = pathKey
        self.presentCount = presentCount
        self.targetedCount = targetedCount
        coverage = presentCount == targetedCount ? .common : .partial
    }
}

public enum LectureSelectionKind: String, Equatable, Sendable {
    case ready
    case empty
    case waiting
    case failed
    case mixed
}

/// `specs/036-mots-cles-inspecteur/data-model.md` : `LectureSelection.kind`.
public struct LectureSelection: Equatable, Sendable {
    public var kind: LectureSelectionKind

    public init(kind: LectureSelectionKind) { self.kind = kind }

    /// `states` suit l'ordre de la cible. `incomplete` : réserve IPTC ou anomalie déjà connue.
    public static func make(states: [KeywordReadingState], presenceCount: Int, incomplete: Bool) -> LectureSelection {
        let waiting = states.contains(.pending)
        let failed = states.contains(.unread)
        let ready = states.allSatisfy { $0 == .withKeywords || $0 == .noKeyword }
        if presenceCount > 0, waiting || failed || !ready {
            return LectureSelection(kind: .mixed)
        }
        if waiting, presenceCount == 0 { return LectureSelection(kind: .waiting) }
        if failed, presenceCount == 0 { return LectureSelection(kind: .failed) }
        if presenceCount == 0, ready, !incomplete { return LectureSelection(kind: .empty) }
        return LectureSelection(kind: .ready)
    }
}

public enum KeywordSelectionRules {
    /// Présences de la cible. Une photo seule est toujours `common`. Une lecture incomplète empêche `common` dès deux photos.
    public static func presences(
        keywordsByPhoto: [[PhotoKeyword]],
        pendingBlocksCommon: Bool
    ) -> [PresenceMotCle] {
        let targeted = keywordsByPhoto.count
        guard targeted > 0 else { return [] }
        var counts: [String: Int] = [:]
        for keywords in keywordsByPhoto {
            for keyword in Set(keywords.map(\.pathKey)) {
                counts[keyword, default: 0] += 1
            }
        }
        return counts.keys.sorted().map { key in
            let present = counts[key] ?? 0
            if targeted == 1 {
                return PresenceMotCle(pathKey: key, presentCount: targeted, targetedCount: targeted)
            }
            if pendingBlocksCommon {
                return PresenceMotCle(pathKey: key, presentCount: min(present, targeted - 1), targetedCount: targeted)
            }
            return PresenceMotCle(pathKey: key, presentCount: present, targetedCount: targeted)
        }
    }

    /// Slice 098 : par mot-clé, photos de la cible d'où la croix d'une pastille le retire vraiment. Il faut une
    /// association posée dans Culling et un fichier qui ne le porte pas : le fichier n'est jamais modifié.
    public static func removableCounts(keywordsByPhoto: [[PhotoKeyword]]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for keywords in keywordsByPhoto {
            var seen = Set<String>()
            for keyword in keywords where seen.insert(keyword.pathKey).inserted {
                if isRemovable(keyword) { counts[keyword.pathKey, default: 0] += 1 }
            }
        }
        return counts
    }

    /// Une photo seule : sa pastille se retire-t-elle par la croix ?
    public static func isRemovable(_ keyword: PhotoKeyword) -> Bool {
        keyword.addedInCulling && !keyword.sources.contains(.image)
    }
}

/// Un nom simple serait absorbé s'il n'existe qu'un chemin hiérarchique qui se termine par lui.
public enum KeywordAbsorption {
    public static func flatWouldMerge(name: String, hierarchicalPaths: [[String]]) -> Bool {
        let needle = KeywordNormalization.comparisonForm(name)
        guard !needle.isEmpty else { return false }
        let matches = hierarchicalPaths.filter { path in
            path.count >= 2 && KeywordNormalization.comparisonForm(path.last ?? "") == needle
        }
        return matches.count == 1
    }
}
