import Foundation

/// Quand l'indexeur de mots-clés range-t-il les lectures en attente (slice 012) ?
/// `waiting ≥ batchSize`, ou délai écoulé, ou lecture terminée, **et** quelque chose attend. La règle ne sait rien
/// d'une minuterie : elle est consultée **après** la lecture d'une photo (pas de garantie de cadence).
public struct IndexerBatchPolicy: Equatable, Sendable {
    public static let standard = IndexerBatchPolicy(batchSize: 50, maximumWriteDelay: 0.25)

    public var batchSize: Int
    public var maximumWriteDelay: TimeInterval

    public init(batchSize: Int, maximumWriteDelay: TimeInterval) {
        self.batchSize = max(1, batchSize)
        self.maximumWriteDelay = max(0, maximumWriteDelay)
    }

    public func shouldWrite(waiting: Int, elapsedSinceLastWrite: TimeInterval, readFinished: Bool) -> Bool {
        guard waiting > 0 else { return false }
        return waiting >= batchSize || elapsedSinceLastWrite >= maximumWriteDelay || readFinished
    }
}
