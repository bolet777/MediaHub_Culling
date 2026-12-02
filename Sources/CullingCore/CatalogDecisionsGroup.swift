import Foundation
import GRDB

/// Une décision à écrire pour une photo. `nil` : « Sans décision » (la ligne est supprimée).
public struct DecisionChange: Equatable, Sendable {
    public var photoID: Int64
    public var decision: PhotoDecision?

    public init(photoID: Int64, decision: PhotoDecision?) {
        self.photoID = photoID
        self.decision = decision
    }
}

/// Décision d'avant une écriture, relevée dans la transaction, pour les photos réellement changées.
public struct PreviousDecision: Equatable, Sendable {
    public var photoID: Int64
    public var decision: PhotoDecision?

    public init(photoID: Int64, decision: PhotoDecision?) {
        self.photoID = photoID
        self.decision = decision
    }
}

/// Bilan d'une écriture groupée. Les tableaux suivent l'ordre de l'entrée, doublons écartés.
public struct GroupDecisionResult: Equatable, Sendable {
    public var changed: [Int64]
    public var unchanged: [Int64]
    public var missing: [Int64]
    public var previous: [PreviousDecision]

    public init(changed: [Int64], unchanged: [Int64], missing: [Int64], previous: [PreviousDecision]) {
        self.changed = changed
        self.unchanged = unchanged
        self.missing = missing
        self.previous = previous
    }
}

extension Catalog {
    /// Écrit plusieurs décisions dans **une** transaction. Une erreur annule tout.
    /// Les doublons sont écartés (le premier gagne). Une entrée vide ne fait rien et ne lève pas.
    /// Une photo absente est ignorée (`missing`) ; les autres sont écrites.
    /// Une photo déjà dans l'état demandé n'est pas réécrite.
    @discardableResult
    public func setDecisions(
        _ changes: [DecisionChange], at date: Date = Date()
    ) throws -> GroupDecisionResult {
        var seen = Set<Int64>()
        var unique: [DecisionChange] = []
        unique.reserveCapacity(changes.count)
        for change in changes where seen.insert(change.photoID).inserted {
            unique.append(change)
        }
        if unique.isEmpty {
            return GroupDecisionResult(changed: [], unchanged: [], missing: [], previous: [])
        }
        return try pool.write { db in
            var changed: [Int64] = []
            var unchanged: [Int64] = []
            var missing: [Int64] = []
            var previous: [PreviousDecision] = []
            for change in unique {
                let applied = try Self.applyDecision(change.decision, photoID: change.photoID, at: date, db: db)
                switch applied.result {
                case .changed:
                    changed.append(change.photoID)
                    previous.append(PreviousDecision(photoID: change.photoID, decision: applied.previous))
                case .unchanged:
                    unchanged.append(change.photoID)
                case .photoNotFound:
                    missing.append(change.photoID)
                }
            }
            return GroupDecisionResult(changed: changed, unchanged: unchanged, missing: missing, previous: previous)
        }
    }
}
