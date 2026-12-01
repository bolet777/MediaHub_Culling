import Foundation

/// Ensemble de tâches annulées ensemble : découverte d'une bibliothèque,
/// vignettes d'une fenêtre. Hors de l'acteur principal (FR-010).
public final class WorkScope: @unchecked Sendable {
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var isCancelled = false
    private let lock = NSLock()

    public init() {}

    /// Lance un travail hors de l'acteur principal. Sans effet si la portée
    /// est déjà annulée.
    @discardableResult
    public func launch(
        priority: TaskPriority = .utility,
        _ operation: @escaping @Sendable () async -> Void
    ) -> Task<Void, Never>? {
        lock.lock()
        defer { lock.unlock() }
        guard !isCancelled else { return nil }
        let id = UUID()
        let task = Task.detached(priority: priority) { [weak self] in
            await operation()
            self?.finish(id)
        }
        tasks[id] = task
        return task
    }

    private func finish(_ id: UUID) {
        lock.lock()
        tasks[id] = nil
        lock.unlock()
    }

    public func cancelAll() {
        lock.lock()
        isCancelled = true
        let running = Array(tasks.values)
        tasks.removeAll()
        lock.unlock()
        running.forEach { $0.cancel() }
    }

    public var activeCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return tasks.count
    }
}

public enum WorkScheduler {
    /// Découpe en lots d'environ `size` éléments. Vérifie l'annulation avant
    /// chaque lot.
    public static func forEachBatch<S: Sequence>(
        of size: Int, in sequence: S,
        _ body: ([S.Element]) throws -> Void
    ) throws {
        var batch: [S.Element] = []
        batch.reserveCapacity(size)
        for element in sequence {
            batch.append(element)
            if batch.count >= size {
                try Task.checkCancellation()
                try body(batch)
                batch.removeAll(keepingCapacity: true)
            }
        }
        if !batch.isEmpty {
            try Task.checkCancellation()
            try body(batch)
        }
    }
}

/// Limite le nombre de décodages simultanés (vignettes).
public actor ConcurrencyLimiter {
    private let limit: Int
    private var running = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(limit: Int) { self.limit = max(1, limit) }

    public func acquire() async {
        if running < limit {
            running += 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    public func release() {
        if waiters.isEmpty {
            running -= 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}
