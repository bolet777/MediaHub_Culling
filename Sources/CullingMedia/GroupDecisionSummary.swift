import CullingCore
import Foundation

/// Comptes de décisions d'une cible (`data-model.md`, section 3). Une photo absente du
/// dictionnaire compte « sans décision ». Le calcul est O(n) et ne lit pas le catalogue.
public struct GroupDecisionSummary: Equatable, Sendable {
    /// Comptes des états présents. Une photo absente du dictionnaire est `nil` (« sans décision »).
    public var counts: [PhotoDecision?: Int]
    public var total: Int
    /// Un seul état est présent (y compris « toutes sans décision »).
    public var isUniform: Bool
    /// L'état commun si `isUniform` : `.some(nil)` quand toutes sont sans décision.
    /// `nil` quand l'état est mixte ou que la cible est vide.
    public var uniformDecision: PhotoDecision??

    public init(counts: [PhotoDecision?: Int], total: Int, isUniform: Bool, uniformDecision: PhotoDecision??) {
        self.counts = counts
        self.total = total
        self.isUniform = isUniform
        self.uniformDecision = uniformDecision
    }

    public var kept: Int { counts[.some(.keep)] ?? 0 }
    public var maybe: Int { counts[.some(.maybe)] ?? 0 }
    public var rejected: Int { counts[.some(.reject)] ?? 0 }
    public var undecided: Int { counts[.none] ?? 0 }

    public static func make(ids: [Int64], decisions: [Int64: PhotoDecision]) -> GroupDecisionSummary {
        var kept = 0, maybe = 0, rejected = 0, undecided = 0
        var seen = Set<Int64>()
        for id in ids where seen.insert(id).inserted {
            switch decisions[id] {
            case .keep: kept += 1
            case .maybe: maybe += 1
            case .reject: rejected += 1
            case nil: undecided += 1
            }
        }
        var counts: [PhotoDecision?: Int] = [:]
        if kept > 0 { counts[.some(.keep)] = kept }
        if maybe > 0 { counts[.some(.maybe)] = maybe }
        if rejected > 0 { counts[.some(.reject)] = rejected }
        if undecided > 0 { counts[.none] = undecided }
        let total = kept + maybe + rejected + undecided
        let kinds = counts.count
        let uniform: PhotoDecision??
        if total > 0, kinds == 1 {
            if kept == total { uniform = .some(.keep) }
            else if maybe == total { uniform = .some(.maybe) }
            else if rejected == total { uniform = .some(.reject) }
            else { uniform = .some(nil) }
        } else {
            uniform = nil
        }
        return GroupDecisionSummary(counts: counts, total: total, isUniform: kinds == 1 && total > 0, uniformDecision: uniform)
    }
}
