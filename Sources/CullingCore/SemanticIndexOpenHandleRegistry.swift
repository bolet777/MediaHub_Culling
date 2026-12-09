import Foundation

/// Compte les instances `SemanticIndex` ouvertes par chemin de fichier SQLite.
public final class SemanticIndexOpenHandleRegistry: @unchecked Sendable {
    public static let shared = SemanticIndexOpenHandleRegistry()

    private let lock = NSLock()
    private var counts: [String: Int] = [:]

    private init() {}

    public func didOpen(databaseURL: URL) {
        let key = SemanticIndexPaths.coordinationPathKey(for: databaseURL)
        lock.lock()
        counts[key, default: 0] += 1
        lock.unlock()
    }

    public func didClose(databaseURL: URL) {
        let key = SemanticIndexPaths.coordinationPathKey(for: databaseURL)
        lock.lock()
        if var count = counts[key] {
            count -= 1
            if count <= 0 {
                counts.removeValue(forKey: key)
            } else {
                counts[key] = count
            }
        }
        lock.unlock()
    }

    public func openCount(for databaseURL: URL) -> Int {
        let key = SemanticIndexPaths.coordinationPathKey(for: databaseURL)
        lock.lock()
        defer { lock.unlock() }
        return counts[key] ?? 0
    }
}