import CullingCore
import CullingMedia
import Foundation

enum NoteWriteActivity: Equatable {
    case started
    case idle
}

/// File, époques et tâche des écritures directes de note.
/// Les vues ne l’observent pas : l’application applique le résultat visible.
@MainActor
final class NoteWriteCoordinator {
    private let catalog: Catalog
    private let access: LibraryAccess
    private let observer: @MainActor () -> any FileObserving
    private let backupDirectory: URL?
    private let notesWriteEnabled: @MainActor (_ libraryID: Int64) -> Bool
    private let onOutcome: @MainActor (DirectFileOutcome, DirectFileTarget, ValeurEcrite?) -> Void
    private let onActivity: @MainActor (NoteWriteActivity) -> Void
    private let onNotesWithdrawn: @MainActor (Int64, ValeurEcrite) -> Void

    private var queue = DirectFileWriteQueue()
    private var valueInFlight: [Int64: ValeurEcrite] = [:]
    private let epochs = FileWriteEpochs()
    private var pump: Task<Void, Never>?
    /// Bibliothèque du travail sorti de la file. La grille affichée peut déjà être une autre.
    private var activeLibraryID: Int64?

    init(
        catalog: Catalog,
        access: LibraryAccess,
        observer: @escaping @MainActor () -> any FileObserving,
        backupDirectory: URL?,
        notesWriteEnabled: @escaping @MainActor (_ libraryID: Int64) -> Bool,
        onOutcome: @escaping @MainActor (DirectFileOutcome, DirectFileTarget, ValeurEcrite?) -> Void,
        onActivity: @escaping @MainActor (NoteWriteActivity) -> Void,
        onNotesWithdrawn: @escaping @MainActor (Int64, ValeurEcrite) -> Void
    ) {
        self.catalog = catalog
        self.access = access
        self.observer = observer
        self.backupDirectory = backupDirectory
        self.notesWriteEnabled = notesWriteEnabled
        self.onOutcome = onOutcome
        self.onActivity = onActivity
        self.onNotesWithdrawn = onNotesWithdrawn
    }

    func isWriting(_ assetID: Int64) -> Bool {
        queue.active == assetID
    }

    func hasPendingWrite(_ assetID: Int64) -> Bool {
        if case .write = queue.pending[assetID] { return true }
        return false
    }

    func sameWriteAlreadyQueued(_ assetID: Int64, _ valeur: ValeurEcrite) -> Bool {
        if case let .write(_, queued, _) = queue.pending[assetID], queued == valeur { return true }
        return valueInFlight[assetID] == valeur && queue.pending[assetID] == nil
    }

    /// Dépose la dernière intention. L’époque est celle du moment, sans l’avancer.
    func stageWrite(_ target: DirectFileTarget, valeur: ValeurEcrite) {
        queue.stage(.write(target, valeur, epochs.current(target.assetID)))
        startPump()
    }

    func stageRestore(_ target: DirectFileTarget) {
        queue.stage(.restore(target))
        startPump()
    }

    func dropPendingWrite(_ assetID: Int64) {
        queue.dropPendingWrite(assetID)
    }

    /// Avance l’époque et retire les écritures pas commencées. Une restauration en attente reste.
    func abandonUnstarted(_ ids: [Int64]) {
        epochs.bump(ids)
        for id in ids { queue.dropPendingWrite(id) }
    }

    func pendingWriteIDs(in libraryID: Int64) -> [Int64] {
        var ids: [Int64] = []
        for (id, work) in queue.pending {
            if case let .write(target, _, _) = work, target.libraryID == libraryID {
                ids.append(id)
            }
        }
        if let active = queue.active, activeLibraryID == libraryID {
            ids.append(active)
        }
        return ids
    }

    func shutDown() {
        pump?.cancel()
        pump = nil
        queue = DirectFileWriteQueue()
        valueInFlight.removeAll()
        activeLibraryID = nil
    }

    private func startPump() {
        guard pump == nil else { return }
        onActivity(.started)
        pump = Task { await self.drain() }
    }

    private func drain() async {
        let backups = backupDirectory ?? FileWriteBackup.directory()
        while !Task.isCancelled, let work = queue.takeNext() {
            activeLibraryID = work.libraryID
            switch work {
            case let .write(target, valeur, epoch):
                valueInFlight[target.assetID] = valeur
                await performWrite(target, valeur: valeur, epoch: epoch, backups: backups)
                valueInFlight[target.assetID] = nil
            case let .restore(target):
                await performRestore(target, backups: backups)
            }
            queue.finish(work.assetID)
            activeLibraryID = nil
        }
        pump = nil
        onActivity(.idle)
        if !queue.pending.isEmpty, !Task.isCancelled {
            startPump()
        }
    }

    private func performWrite(
        _ target: DirectFileTarget, valeur: ValeurEcrite, epoch: UInt64, backups: URL
    ) async {
        // État en mémoire : aucune lecture du catalogue sur le fil d’interface.
        guard notesWriteEnabled(target.libraryID) else {
            onNotesWithdrawn(target.assetID, valeur)
            return
        }
        let currentObserver = observer()
        let writeEpochs = epochs
        let writeCatalog = catalog
        let writeAccess = access
        let outcome = await FileActivitySerializer.shared.run {
            await Task.detached(priority: .userInitiated) {
                await DirectFileWriteExecution.write(
                    catalog: writeCatalog, access: writeAccess, observer: currentObserver, target: target,
                    valeur: valeur, epoch: epoch, epochs: writeEpochs, backups: backups
                )
            }.value
        }
        adoptRebase(of: outcome, from: target)
        onOutcome(outcome, target, valeur)
    }

    private func performRestore(_ target: DirectFileTarget, backups: URL) async {
        let currentObserver = observer()
        let writeCatalog = catalog
        let writeAccess = access
        let outcome = await FileActivitySerializer.shared.run {
            await Task.detached(priority: .userInitiated) {
                await DirectFileWriteExecution.restore(
                    catalog: writeCatalog, access: writeAccess, observer: currentObserver,
                    target: target, backups: backups
                )
            }.value
        }
        onOutcome(outcome, target, nil)
    }

    /// L’identité produite ne reprend une intention en attente que si le fichier est encore celui-là.
    private func adoptRebase(of outcome: DirectFileOutcome, from old: DirectFileTarget) {
        guard case let .completed(reason, rebase, _) = outcome, reason == nil, let rebase else { return }
        guard fileStill(rebase) else { return }
        queue.rebasePendingWrite(assetID: old.assetID, from: old, to: rebase)
    }

    private func fileStill(_ target: DirectFileTarget) -> Bool {
        let root = URL(fileURLWithPath: target.rootPath)
        let identity = observer().rootIdentity(of: root)
        guard let seen = observer().observe(
            fileAt: root.appendingPathComponent(target.relativePath), root: identity, at: Date()
        ) else { return false }
        return seen.size == target.size && seen.mtimeNs == target.mtimeNs && seen.fileNo == target.fileNo
    }
}

private extension DirectFileWork {
    var libraryID: Int64 {
        switch self {
        case let .write(target, _, _): return target.libraryID
        case let .restore(target): return target.libraryID
        }
    }
}
