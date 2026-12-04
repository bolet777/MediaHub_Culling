import CullingCore
import Foundation

/// Identifiants visibles, lus par la synchronisation hors du fil d'interface.
public final class PickVisibleIDs: @unchecked Sendable {
    private let lock = NSLock()
    private var ids: [Int64] = []

    public init() {}

    public func set(_ ids: [Int64]) {
        lock.lock()
        self.ids = ids
        lock.unlock()
    }

    public func get() -> [Int64] {
        lock.lock()
        defer { lock.unlock() }
        return ids
    }
}

/// Lecture progressive. Le catalogue est parcouru ; seuls les fichiers nouveaux
/// ou potentiellement modifiés sont ouverts, en-tête seulement, deux à la fois.
public struct PickSyncIndexer: Sendable {
    private let catalog: Catalog

    public init(catalog: Catalog) {
        self.catalog = catalog
    }

    public func run(
        libraryID: Int64,
        root: URL,
        force: Bool,
        visible: @escaping @Sendable () -> [Int64],
        progress: @escaping @Sendable (_ done: Int, _ total: Int) -> Void
    ) async -> PickSyncStats {
        let rows: [PickAssetRow]
        do { rows = try catalog.pickRows(inLibrary: libraryID) }
        catch { return PickSyncStats(cancelled: true) }
        let plan = PickPlan.make(rows: rows, force: force, visible: visible())
        var stats = PickSyncStats(considered: plan.considered, skippedUnchanged: plan.skippedUnchanged)
        var pending = plan.items
        let total = pending.count
        progress(0, total)
        var done = 0
        var lastVisible = visible()
        while !pending.isEmpty {
            if Task.isCancelled {
                stats.cancelled = true
                break
            }
            let current = visible()
            if current != lastVisible {
                lastVisible = current
                promote(&pending, visible: current)
            }
            let count = min(40, pending.count)
            let chunk = Array(pending.prefix(count))
            pending.removeFirst(count)
            let reads = await read(chunk, root: root, stats: &stats)
            if Task.isCancelled {
                stats.cancelled = true
                break
            }
            do {
                let counts = try catalog.applyPickReads(reads)
                stats.applied += counts.applied
                stats.stale += counts.stale
            } catch {
                stats.cancelled = true
                break
            }
            done += count
            progress(done, total)
        }
        return stats
    }

    private func read(
        _ items: [PickWorkItem], root: URL, stats: inout PickSyncStats
    ) async -> [PickReadApply] {
        await withTaskGroup(of: (Int, PickReadApply, Int, Bool).self) { group in
            var remaining = items.enumerated().makeIterator()
            func schedule() -> Bool {
                guard let (offset, item) = remaining.next() else { return false }
                group.addTask {
                    switch item.action {
                    case .markUnsupported:
                        return (offset, PickReadApply(
                            assetID: item.id, kind: .unsupported, size: item.size, mtime: item.mtime
                        ), 0, false)
                    case .readMetadata:
                        let header = PickLabelFile.readHeader(at: root.appendingPathComponent(item.relativePath))
                        return (offset, PickReadApply(
                            assetID: item.id, kind: header.kind, size: item.size, mtime: item.mtime
                        ), header.bytesInspected, true)
                    }
                }
                return true
            }
            for _ in 0..<2 where schedule() {}
            var found: [(Int, PickReadApply, Int, Bool)] = []
            while let item = await group.next() {
                found.append(item)
                _ = schedule()
            }
            found.sort { $0.0 < $1.0 }
            for item in found {
                stats.headerBytes += item.2
                if item.3 { stats.filesOpened += 1 }
            }
            return found.map(\.1)
        }
    }

    private func promote(_ items: inout [PickWorkItem], visible: [Int64]) {
        guard !visible.isEmpty, !items.isEmpty else { return }
        let rank = Dictionary(uniqueKeysWithValues: visible.enumerated().map { ($0.element, $0.offset) })
        items.sort { left, right in
            let leftRank = rank[left.id] ?? Int.max
            let rightRank = rank[right.id] ?? Int.max
            if leftRank != rightRank { return leftRank < rightRank }
            return left.id < right.id
        }
    }
}
