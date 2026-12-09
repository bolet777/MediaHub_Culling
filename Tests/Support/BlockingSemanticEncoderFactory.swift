import CullingCore
import CullingMedia
import Foundation

/// Bloque `makeEncoder` jusqu'à annulation de la tâche (vérifie réactivité MainActor).
public final class BlockingSemanticEncoderFactory: @unchecked Sendable {
    private let lock = NSLock()
    public private(set) var enteredFactory = false

    public init() {}

    public func makeEncoder(catalog: Catalog) throws -> any SemanticImageEncoding {
        _ = catalog
        lock.lock()
        enteredFactory = true
        lock.unlock()
        while !Task.isCancelled {
            Thread.sleep(forTimeInterval: 0.005)
        }
        throw CancellationError()
    }
}