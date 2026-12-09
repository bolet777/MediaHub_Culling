import CullingCore
import CullingMedia
import Foundation

/// Encodeur simulé bloqué sur une barrière explicite (tests d'invalidation, sans temporisation).
public final class BarrierSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    private let inner: DeterministicSemanticImageEncoder
    private let lock = NSLock()
    private var gate = DispatchSemaphore(value: 0)

    public var isSimulated: Bool { space.isSimulated }

    public init(space: SemanticVectorSpace = .testMockV1, label: String = "barrier-mock") {
        self.space = space
        inner = DeterministicSemanticImageEncoder(space: space, label: label)
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        gate.wait()
        return try inner.encode(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
    }

    public func releaseBarrier() {
        gate.signal()
    }

    public func resetBarrier() {
        lock.lock()
        gate = DispatchSemaphore(value: 0)
        lock.unlock()
    }
}