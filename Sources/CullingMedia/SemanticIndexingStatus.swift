import Foundation

/// Publication interne d'une indexation en cours (slice 041 T019, sans UI).
public struct SemanticIndexingStatus: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        case idle
        case running(completed: Int, total: Int)
        case encoding(assetID: Int64, completed: Int, total: Int)
    }

    public var phase: Phase

    public init(phase: Phase) {
        self.phase = phase
    }
}