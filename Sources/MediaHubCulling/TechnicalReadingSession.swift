import CullingCore
import CullingMedia
import Foundation

struct TechnicalJobStatus: Equatable {
    enum Phase: Equatable {
        case running
        case completed
        case cancelled
    }

    var jobID: String
    var libraryID: Int64
    var assetIDs: [Int64]
    var done: Int
    var phase: Phase
}

final class TechnicalRunGate: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    /// Annulation et écriture partagent le verrou : une photo quittée n'est pas enregistrée.
    func store(_ record: TechnicalRecord, in catalog: Catalog) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { return false }
        do {
            try catalog.upsertTechnical(record)
            return true
        } catch {
            return false
        }
    }
}
