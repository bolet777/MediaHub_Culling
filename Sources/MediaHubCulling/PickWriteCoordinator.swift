import CullingCore
import CullingMedia
import Foundation

/// File, époques et tâche des écritures de décision (`digiKam:PickLabel`).
/// Les vues ne l’observent pas : l’application prépare les intentions (activation, accès, dialogues)
/// et rafraîchit l’avis visible quand une écriture se termine.
@MainActor
final class PickWriteCoordinator {
    private struct Job {
        var assetID: Int64
        var epoch: UInt64
        var force: Bool
        var rebind: Bool
    }

    private let catalog: Catalog
    private let access: LibraryAccess
    private let observer: @MainActor () -> any FileObserving
    private let backupDirectory: URL?
    private let onSettled: @MainActor () -> Void

    private let epochs = FileWriteEpochs()
    private var jobs: [Job] = []
    /// Photo dont l’écriture est sortie de la file et n’a pas encore fini.
    private var inFlight: Int64?
    /// Identité produite par une écriture de cette file, pour enchaîner une annulation sans la prendre
    /// pour une modification externe.
    private var writtenIdentity: [Int64: PickLabelFile.Fingerprint] = [:]
    private var pump: Task<Void, Never>?

    init(
        catalog: Catalog,
        access: LibraryAccess,
        observer: @escaping @MainActor () -> any FileObserving,
        backupDirectory: URL?,
        onSettled: @escaping @MainActor () -> Void
    ) {
        self.catalog = catalog
        self.access = access
        self.observer = observer
        self.backupDirectory = backupDirectory
        self.onSettled = onSettled
    }

    /// Avance l’époque de chaque photo et remplace son travail en attente par celui-ci.
    func enqueue(_ ids: [Int64], force: Bool, rebind: Bool) {
        epochs.bump(ids)
        for id in ids {
            jobs.removeAll { $0.assetID == id }
            jobs.append(Job(assetID: id, epoch: epochs.current(id), force: force, rebind: rebind))
        }
        startPump()
    }

    /// Retire les écritures pas encore faites des photos choisies. Celle déjà remplacée dans le fichier reste.
    func abandonUnstarted(where belongs: (Int64) -> Bool) {
        var ids = jobs.map(\.assetID).filter(belongs)
        if let active = inFlight, belongs(active) { ids.append(active) }
        epochs.bump(ids)
        let dropped = Set(ids)
        jobs.removeAll { dropped.contains($0.assetID) }
    }

    /// Changement de bibliothèque : les travaux en attente et les identités écrites sont oubliés.
    /// L’écriture en cours finit ; les époques restent.
    func forgetPending() {
        jobs.removeAll()
        writtenIdentity.removeAll()
    }

    func shutDown() {
        pump?.cancel()
        pump = nil
        jobs.removeAll()
        writtenIdentity.removeAll()
    }

    private func startPump() {
        guard pump == nil else { return }
        pump = Task { await self.drain() }
    }

    private func drain() async {
        let backups = backupDirectory ?? FileWriteBackup.directory()
        while !Task.isCancelled, !jobs.isEmpty {
            let job = jobs.removeFirst()
            if epochs.current(job.assetID) != job.epoch { continue }
            inFlight = job.assetID
            await write(assetID: job.assetID, epoch: job.epoch, force: job.force, rebind: job.rebind, backups: backups)
            inFlight = nil
        }
        pump = nil
        if !jobs.isEmpty { startPump() }
    }

    /// Le fichier capturé au geste, ou celui qu'une note de Culling vient d'écrire.
    /// Tout autre fichier arrête l'écriture.
    private static func fingerprint(
        catalog: Catalog, assetID: Int64, url: URL, captured: PickLabelFile.Fingerprint
    ) -> PickLabelFile.Fingerprint? {
        guard let now = PickLabelFile.fingerprint(of: url) else { return nil }
        if now.matches(captured) { return now }
        guard let photo = try? catalog.photo(id: assetID) else { return nil }
        let adopted = PickLabelFile.Fingerprint(
            size: Int(photo.byteSize), mtime: photo.modifiedAt.timeIntervalSince1970
        )
        guard now.matches(adopted),
              (try? catalog.ownStarExplainsFile(
                assetID: assetID, size: photo.byteSize, modifiedAt: adopted.mtime
              )) == true
        else { return nil }
        return now
    }

    private func write(assetID: Int64, epoch: UInt64, force: Bool, rebind: Bool, backups: URL) async {
        let catalog = self.catalog
        let epochs = self.epochs
        guard let photo = try? catalog.photo(id: assetID),
              let library = try? catalog.library(id: photo.libraryId)
        else { return }
        guard library.decisionsWriteEnabled == true, epochs.current(assetID) == epoch else { return }
        let stored: PhotoDecision?
        do { stored = try catalog.decision(forPhoto: assetID) }
        catch { return }
        guard epochs.current(assetID) == epoch else { return }
        let opened = access.openWrite(library)
        guard case let .granted(session, _) = opened else {
            try? catalog.notePickFailure(assetID: assetID, failure: "access")
            onSettled()
            return
        }
        defer { session.stop() }
        let url = session.url.appendingPathComponent(photo.relativePath)
        guard let live = PickLabelFile.fingerprint(of: url) else {
            try? catalog.notePickFailure(assetID: assetID, failure: "unreadable")
            onSettled()
            return
        }
        let catalogIdentity = PickLabelFile.Fingerprint(
            size: Int(photo.byteSize), mtime: photo.modifiedAt.timeIntervalSince1970
        )
        let own = writtenIdentity[assetID]?.matches(live) ?? false
        let baseline = try? catalog.pickBaseline(forPhoto: assetID)
        let header = PickLabelFile.readHeader(at: url).kind
        let gate = PickSyncRules.writeGate(
            local: stored, file: header, baseline: baseline,
            identityMatches: rebind || live.matches(catalogIdentity), ownWrite: own, force: force
        )
        let label = PickFileLabel.written(for: stored)
        switch gate {
        case .conflict:
            if case let .label(fileLabel) = header {
                try? catalog.notePickConflict(assetID: assetID, label: fileLabel)
            } else {
                try? catalog.notePickFailure(assetID: assetID, failure: "externalChange")
            }
            onSettled()
            return
        case .externalChange:
            try? catalog.notePickFailure(assetID: assetID, failure: "externalChange")
            onSettled()
            return
        case .unreadable:
            try? catalog.notePickFailure(assetID: assetID, failure: "unreadable")
            onSettled()
            return
        case .already:
            try? catalog.notePickWritten(
                assetID: assetID, label: label, decision: stored,
                observedSize: photo.byteSize, observedMTime: photo.modifiedAt, adoption: nil
            )
            onSettled()
            return
        case .write:
            break
        }
        guard epochs.current(assetID) == epoch else { return }
        let attempt: String?? = await FileActivitySerializer.shared.run { () -> String?? in
            guard epochs.current(assetID) == epoch,
                  (try? catalog.library(id: photo.libraryId))?.decisionsWriteEnabled == true
            else { return nil }
            let fingerprint = Self.fingerprint(catalog: catalog, assetID: assetID, url: url, captured: live)
            guard let fingerprint else { return .some("externalChange") }
            return .some(PickLabelFile.write(at: url, label: label, backupDirectory: backups, fingerprint: fingerprint))
        }
        guard let failure = attempt else { return }
        let confirmed = failure == nil
            && PickLabelFile.readHeader(at: url).kind == .label(label)
            ? PickLabelFile.fingerprint(of: url) : nil
        if let produced = confirmed {
            writtenIdentity[assetID] = produced
        }
        guard epochs.current(assetID) == epoch else { return }
        if let produced = confirmed {
            let fileObserver = observer()
            let identity = fileObserver.rootIdentity(of: session.url)
            var seen = fileObserver.observe(fileAt: url, root: identity, at: Date())
            seen?.basis = .observed
            let adoption = seen.map {
                FileWriteAdoption(
                    size: Int64(produced.size),
                    modifiedAt: Date(timeIntervalSince1970: produced.mtime),
                    observation: $0
                )
            }
            try? catalog.notePickWritten(
                assetID: assetID, label: label, decision: stored,
                observedSize: Int64(produced.size),
                observedMTime: Date(timeIntervalSince1970: produced.mtime),
                adoption: adoption
            )
        } else if failure != nil {
            try? catalog.notePickFailure(assetID: assetID, failure: failure ?? "unreadable")
        } else {
            try? catalog.notePickFailure(assetID: assetID, failure: "externalChange")
        }
        onSettled()
    }
}
