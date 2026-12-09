import Foundation

/// Identité figée au début d'un encodage (slice 041).
public struct SemanticEncodingCapture: Sendable, Equatable {
    public var catalogInstanceID: UUID
    public var assetID: Int64
    public var binding: SemanticSourceBinding
    public var vectorSpaceID: String
    public var encodingSequence: Int64
    /// Génération d'invalidation de l'espace au `beginEncoding` (jeton vérifié au commit).
    public var encodingEpoch: Int64

    public init(
        catalogInstanceID: UUID,
        assetID: Int64,
        binding: SemanticSourceBinding,
        vectorSpaceID: String,
        encodingSequence: Int64,
        encodingEpoch: Int64
    ) {
        self.catalogInstanceID = catalogInstanceID
        self.assetID = assetID
        self.binding = binding
        self.vectorSpaceID = vectorSpaceID
        self.encodingSequence = encodingSequence
        self.encodingEpoch = encodingEpoch
    }
}

public enum SemanticEncodingCommitOutcome: Sendable, Equatable {
    case committed
    case superseded
    case cancelled
    case sourceChanged
    case photoRemoved
    case vectorRejected
    case diskFull
    case spaceInvalidated
    case failedRecorded
}