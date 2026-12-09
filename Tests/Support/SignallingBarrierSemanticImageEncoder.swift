import CullingCore
import CullingMedia
import Foundation

/// `encode` bloque jusqu'à `releaseBarrier()` ; signale chaque entrée dans `encode`.
public final class SignallingBarrierSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    private let inner: DeterministicSemanticImageEncoder
    private let gate = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var encodeEnteredHandler: (@Sendable () -> Void)?
    private var released = false

    public var isSimulated: Bool { space.isSimulated }

    public init(space: SemanticVectorSpace = .testMockV1, label: String = "signalling-barrier-mock") {
        self.space = space
        inner = DeterministicSemanticImageEncoder(space: space, label: label)
    }

    public func onEncodeEntered(_ handler: @escaping @Sendable () -> Void) {
        lock.lock()
        encodeEnteredHandler = handler
        lock.unlock()
    }

    public func resetBarrier() {
        lock.lock()
        released = false
        lock.unlock()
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

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        lock.lock()
        let handler = encodeEnteredHandler
        lock.unlock()
        handler?()
        gate.wait()
        return try inner.encode(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
    }
}

/// Compte les appels à `encode` (thread-safe).
public final class EncodeInvocationTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    public init() {}

    public var encodeCallCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    public func recordEncode() {
        lock.lock()
        count += 1
        lock.unlock()
    }
}

/// Lance `CancellationError` à chaque appel `encode`.
public final class CancellingSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    public var isSimulated: Bool { space.isSimulated }

    public init(space: SemanticVectorSpace = .testMockV1) {
        self.space = space
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        _ = photo
        _ = sourceFileURL
        _ = fingerprint
        throw CancellationError()
    }
}