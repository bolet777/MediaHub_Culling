import CullingCore
import CullingMedia
import Foundation

/// Bloque uniquement le **premier** appel à `encode`, puis laisse passer les suivants.
public final class FirstEncodeBarrierSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    private let inner: DeterministicSemanticImageEncoder
    private let lock = NSLock()
    private var gate = DispatchSemaphore(value: 0)
    private var blockNextEncode = true
    private var released = false

    public var isSimulated: Bool { space.isSimulated }

    public init(space: SemanticVectorSpace = .testMockV1, label: String = "first-barrier-mock") {
        self.space = space
        inner = DeterministicSemanticImageEncoder(space: space, label: label)
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        var shouldWait = false
        lock.lock()
        if blockNextEncode {
            blockNextEncode = false
            shouldWait = true
        }
        lock.unlock()
        if shouldWait {
            gate.wait()
        }
        return try inner.encode(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
    }

    public func releaseBarrier() {
        lock.lock()
        guard !released else {
            lock.unlock()
            return
        }
        released = true
        lock.unlock()
        gate.signal()
    }
}