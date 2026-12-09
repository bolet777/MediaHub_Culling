import CullingCore
import Foundation

/// Sessions d'indexation sémantique encore vivantes (runs `SemanticIndexer` en cours).
public final class SemanticEncodingSessionRegistry: @unchecked Sendable {
    public static let shared = SemanticEncodingSessionRegistry()

    private let lock = NSLock()
    private var active = Set<UUID>()
    private var paths: [UUID: String] = [:]

    /// Essai : bloque `withActiveSessions` jusqu'à `release()` (coordination recovery).
    public var testingRecoverCoordinationGate: (() -> Void)?
    public var testingRecoverCoordinationRelease: (() -> Void)?

    private init() {}

    public func register(_ sessionID: UUID, semanticDatabasePath: String? = nil) {
        lock.lock()
        active.insert(sessionID)
        if let semanticDatabasePath {
            paths[sessionID] = semanticDatabasePath
        } else {
            paths.removeValue(forKey: sessionID)
        }
        lock.unlock()
    }

    public func unregister(_ sessionID: UUID) {
        lock.lock()
        active.remove(sessionID)
        paths.removeValue(forKey: sessionID)
        lock.unlock()
    }

    public func snapshot() -> Set<UUID> {
        lock.lock()
        defer { lock.unlock() }
        return active
    }

    public func activeSessions(onDatabasePath path: String) -> Set<UUID> {
        let normalized = SemanticIndexPaths.coordinationPathKey(for: URL(fileURLWithPath: path))
        lock.lock()
        defer { lock.unlock() }
        return Set(active.filter { sessionID in
            guard let sessionPath = paths[sessionID] else { return false }
            return sessionPath == normalized
        })
    }

    /// Exécute `body` avec le verrou tenu : aucune `register`/`unregister` pendant l'appel.
    public func withActiveSessions<T>(_ body: (Set<UUID>) throws -> T) rethrows -> T {
        lock.lock()
        if let gate = testingRecoverCoordinationGate {
            gate()
        }
        defer { lock.unlock() }
        return try body(active)
    }
}