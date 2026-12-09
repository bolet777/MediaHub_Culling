import CullingCore
import CullingMedia
import Foundation

/// Enregistre chaque `encode` dans un `EncodeInvocationTracker` puis délègue.
public final class TrackingSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    private let inner: DeterministicSemanticImageEncoder
    private let tracker: EncodeInvocationTracker

    public var isSimulated: Bool { space.isSimulated }

    public init(space: SemanticVectorSpace = .testMockV1, tracker: EncodeInvocationTracker) {
        self.space = space
        self.tracker = tracker
        inner = DeterministicSemanticImageEncoder(space: space, label: "tracking-mock")
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        tracker.recordEncode()
        return try inner.encode(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
    }
}