import CullingCore
import Foundation

/// Comptes de notes d'une cible. Une photo absente du dictionnaire compte « sans note ».
/// Le calcul ne lit pas le catalogue.
public struct GroupRatingSummary: Equatable, Sendable {
    /// Nombre de photos par note (clé 1 à 5) et sans note (clé 0). Les comptes nuls sont absents.
    public var counts: [Int: Int]
    public var total: Int
    public var isUniform: Bool
    /// Note commune si l'état est uniforme et qu'une note est posée. `nil` si toutes sont sans note,
    /// si l'état est mixte, ou si la cible est vide.
    public var uniformRating: PhotoRating?

    public init(counts: [Int: Int], total: Int, isUniform: Bool, uniformRating: PhotoRating?) {
        self.counts = counts
        self.total = total
        self.isUniform = isUniform
        self.uniformRating = uniformRating
    }

    public static func make(ids: [Int64], ratings: [Int64: PhotoRating]) -> GroupRatingSummary {
        make(ids: ids, keys: ratings.mapValues(\.value))
    }

    /// Clé 0 : sans note. Clé -1 : état à vérifier, qui n'est pas une absence de note.
    public static func make(ids: [Int64], keys: [Int64: Int]) -> GroupRatingSummary {
        var counts: [Int: Int] = [:]
        var seen = Set<Int64>()
        for id in ids where seen.insert(id).inserted {
            let key = keys[id] ?? 0
            counts[key, default: 0] += 1
        }
        counts = counts.filter { $0.value > 0 }
        let present = counts.keys.filter { $0 != 0 }
        let uniform = counts.count <= 1
        let uniformRating = uniform ? present.first.flatMap(PhotoRating.init) : nil
        return GroupRatingSummary(
            counts: counts, total: seen.count, isUniform: uniform, uniformRating: uniformRating
        )
    }

    /// Segments d’une phrase mixte (traduction dans l’application).
    public var mixedPhraseSegments: [GroupRatingPhraseSegment]? {
        guard !isUniform, total > 0 else { return nil }
        var parts: [GroupRatingPhraseSegment] = []
        for stars in stride(from: 5, through: 1, by: -1) {
            guard let count = counts[stars], count > 0 else { continue }
            parts.append(.starCount(stars: stars, count: count))
        }
        if let none = counts[0], none > 0 {
            parts.append(.unrated(count: none))
        }
        if let review = counts[-1], review > 0 {
            parts.append(.review(count: review))
        }
        return parts
    }
}

public enum GroupRatingPhraseSegment: Equatable, Sendable {
    case starCount(stars: Int, count: Int)
    case unrated(count: Int)
    case review(count: Int)
}

public enum GroupRatingRatingLabel: Equatable, Sendable {
    case none
    case stars(Int)
    case unreadable
}
