import CullingCore
import CullingMedia
import Foundation

/// Double d'encodage qui suit la concurrence réelle (essais 043).
public final class ConcurrentSemanticImageEncoder: SemanticImageEncoding, @unchecked Sendable {
    public let space: SemanticVectorSpace
    public var isSimulated: Bool { space.isSimulated }

    private let inner: DeterministicSemanticImageEncoder
    private let lock = NSLock()
    private var inFlight = 0
  public private(set) var maxObservedInFlight = 0

    public init(space: SemanticVectorSpace = .testMockV1, label: String = "concurrent-mock") {
        self.space = space
        inner = DeterministicSemanticImageEncoder(space: space, label: label)
    }

    public func encode(
        photo: Photo,
        sourceFileURL: URL,
        fingerprint: SemanticSourceFingerprint
    ) throws -> Data {
        lock.lock()
        inFlight += 1
        maxObservedInFlight = max(maxObservedInFlight, inFlight)
        lock.unlock()
        defer {
            lock.lock()
            inFlight -= 1
            lock.unlock()
        }
        if Task.isCancelled { throw CancellationError() }
        usleep(2_000)
        return try inner.encode(photo: photo, sourceFileURL: sourceFileURL, fingerprint: fingerprint)
    }

    public func resetConcurrencyStats() {
        lock.lock()
        inFlight = 0
        maxObservedInFlight = 0
        lock.unlock()
    }
}