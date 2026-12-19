import CullingCore
import CullingMedia
import Foundation

/// Chantier W4 : planification des écritures de note dans les fichiers, au-dessus de `NoteWriteCoordinator`
/// (inchangé) : écriture directe, reprise, relance, abandon, registre d'un groupe, échecs et diagnostics.
/// Non observé : aucune vue ne l'affiche ; `AppModel` prévient le menu de la note quand l'activité le change.
@MainActor
final class NoteWriteScheduling {
    /// Ce que la planification lit d'`AppModel`, à l'appel.
    struct Context {
        var photo: (Int64) -> Photo?
        var library: (Int64) -> Bibliotheque?
        var catalog: () -> Catalog?
        /// Identité légère du fichier au geste (`nil` : fichier introuvable).
        var target: (Photo, Bibliotheque) -> DirectFileTarget?
        /// Notes accordées et signet utilisable ; sinon l'avis est posé.
        var notesWritable: (Bibliotheque) -> Bool
        var showError: (String?) -> Void
        /// Bilan d'un groupe : échecs et fichiers absents seulement ; `Bool` : relance proposée.
        var publishGroupBalance: (GroupWriteLedger, Bool) -> Void
        let notes: NoteStateModel
        let writeAccess: WriteAuthorizationModel
    }

    /// Connecté une fois, dans l'`init` d'`AppModel`.
    private var context: Context!
    private var notes: NoteStateModel { context.notes }
    /// File, époques et drainage des notes. Absent si le catalogue n'a pas pu s'ouvrir.
    private var coordinator: NoteWriteCoordinator?
    /// Détail technique du dernier échec, pour le message. Perdu au relancement : la raison classée reste.
    private var writeDiagnostics: [Int64: String] = [:]
    private var groupWriteLedger: GroupWriteLedger?
    /// Intention locale encore à recopier, y compris quand une écriture vérifiée précédente reste affichée.
    private var deferredFileWrites: Set<Int64> = []
    /// Posé avant la tâche, dès le clic. Un second clic ne lance rien.
    /// Slice 090 : pas publié. Seul le menu de la note en dépend ; `AppModel.applyNoteWriteActivity` ne prévient les
    /// vues que si ce menu change.
    private(set) var fileWriteInFlight = false
    private(set) var fileWriteLaunches = 0

    func connect(_ context: Context) {
        self.context = context
    }

    func attach(_ coordinator: NoteWriteCoordinator?) {
        self.coordinator = coordinator
    }

    func shutDown() {
        coordinator?.shutDown()
    }

    func isWriting(_ photoID: Int64) -> Bool {
        coordinator?.isWriting(photoID) ?? false
    }

    func hasPendingWrite(_ photoID: Int64) -> Bool {
        coordinator?.hasPendingWrite(photoID) ?? false
    }

    func diagnostic(for photoID: Int64) -> String? {
        writeDiagnostics[photoID]
    }

    func recordActivity(_ activity: NoteWriteActivity) {
        switch activity {
        case .started:
            fileWriteLaunches += 1
            fileWriteInFlight = true
        case .idle:
            fileWriteInFlight = false
        }
    }

    /// Relance les notes de ces photos encore à écrire (en attente, différées ou en échec qui se relance).
    func retry(_ ids: [Int64]) {
        for id in ids {
            let record = notes.fileWrites[id]
            let waiting = deferredFileWrites.contains(id)
                || record?.kind == .pending
                || (record?.kind == .failed && FileWriteCopy.retries(record?.failureReason))
            guard waiting, let valeur = localValue(for: id) else { continue }
            schedule(photoID: id, valeur: valeur)
        }
    }

    func wouldReplace(_ photo: Photo, valeur: ValeurEcrite) -> Bool {
        if sameWriteAlreadyQueued(photo.id, valeur) { return false }
        guard let library = context.library(photo.libraryId),
              let target = context.target(photo, library)
        else { return true }
        if sameVerifiedUnchanged(photo.id, valeur: valeur, target: target) { return false }
        return !storedNoteMatchesCurrentFile(photo.id, valeur: valeur, target: target)
    }

    /// La note déjà lue sur ce fichier est la valeur demandée. Un changement de taille
    /// ou de date, à lui seul, ne justifie pas une écriture. Une lecture plus ancienne
    /// que le fichier actuel ne compte pas : elle n'a pas vu la modification.
    private func storedNoteMatchesCurrentFile(
        _ photoID: Int64, valeur: ValeurEcrite, target: DirectFileTarget
    ) -> Bool {
        guard let read = notes.fileRatings[photoID], let readAt = read.readAt else { return false }
        let live = Double(target.mtimeNs) / 1_000_000_000
        guard readAt.timeIntervalSince1970 + 0.002 >= live else { return false }
        if read.imageFailed { return false }
        switch (read.imageToken, valeur.etoiles) {
        case (.absent, nil), (.zero, nil):
            return true
        case let (.stars(count), stars?):
            return count == stars
        default:
            return false
        }
    }

    private func sameVerifiedUnchanged(_ photoID: Int64, valeur: ValeurEcrite, target: DirectFileTarget) -> Bool {
        guard let record = notes.fileWrites[photoID], record.kind == .verified,
              let size = record.adoptedSize, let nanos = record.adoptedMTimeNs,
              size == target.size, nanos == target.mtimeNs
        else { return false }
        if valeur.etoiles == nil { return record.requestedClear || record.stars == nil }
        return record.stars == valeur.etoiles && !record.requestedClear
    }

    private func sameWriteAlreadyQueued(_ photoID: Int64, _ valeur: ValeurEcrite) -> Bool {
        coordinator?.sameWriteAlreadyQueued(photoID, valeur) ?? false
    }

    /// Pose l'intention figée. Le panneau accepté pour ce dossier poursuit cette intention.
    /// Annulation ou autre dossier : la note locale reste, rien n'est mis en file.
    @discardableResult
    func schedule(photoID: Int64, valeur: ValeurEcrite) -> Bool {
        guard let photo = context.photo(photoID) else { return false }
        let ext = photo.fileExtension.lowercased()
        let title = URL(fileURLWithPath: photo.relativePath).lastPathComponent
        guard photo.state == .present else {
            recordFailure(assetID: photo.id, valeur: valeur, reason: .missing, detail: nil, fileName: title)
            return false
        }
        guard RatingFileWrite.extensionEcrivable(ext) else {
            // Slice 071 : un format non écrit n'est pas un échec ; la note reste dans Culling, sans message.
            recordFailure(assetID: photo.id, valeur: valeur, reason: .formatRefused, detail: nil, fileName: title, announce: false)
            return false
        }
        guard let library = context.library(photo.libraryId) else { return false }
        guard let target = context.target(photo, library) else {
            recordFailure(assetID: photo.id, valeur: valeur, reason: .missing, detail: nil, fileName: title)
            return false
        }
        if sameVerifiedUnchanged(photo.id, valeur: valeur, target: target)
            || sameWriteAlreadyQueued(photo.id, valeur)
            || storedNoteMatchesCurrentFile(photo.id, valeur: valeur, target: target) {
            deferredFileWrites.remove(photo.id)
            return true
        }
        guard context.notesWritable(library) else {
            rememberUnwritten(photo.id, valeur: valeur)
            return false
        }
        deferredFileWrites.remove(photo.id)
        coordinator?.stageWrite(target, valeur: valeur)
        return true
    }

    /// Retire les écritures pas encore remplacées. Une écriture dont les octets
    /// ont déjà été remplacés n'est pas défaite.
    func abandonUnstarted(_ ids: [Int64]) {
        coordinator?.abandonUnstarted(ids)
    }

    private func recordFailure(
        assetID: Int64, valeur: ValeurEcrite?, reason: FileWriteFailure,
        detail: String? = nil, fileName: String? = nil, announce: Bool = true
    ) {
        if let detail { writeDiagnostics[assetID] = detail }
        if announce {
            let name = fileName ?? context.photo(assetID).map {
                URL(fileURLWithPath: $0.relativePath).lastPathComponent
            } ?? AppShellText.defaultPhotoName
            context.showError(FileWriteCopy.blocked(fileName: name, reason: reason, detail: detail ?? writeDiagnostics[assetID]))
        }
        guard let catalog = context.catalog() else { return }
        try? catalog.recordFileWrite(
            assetID: assetID, kind: .failed, failure: reason,
            stars: valeur?.etoiles, requestedClear: valeur.map { $0.etoiles == nil } ?? false,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil,
            adoption: nil, imageToken: nil
        )
    }

    func apply(
        _ outcome: DirectFileOutcome, target: DirectFileTarget, valeur: ValeurEcrite?
    ) {
        let grouped = groupWriteLedger != nil
        switch outcome {
        case .skipped:
            break
        case let .superseded(read):
            // Slice 072 : la note posée ailleurs après le geste gagne, sans message. Sa lecture est
            // enregistrée et devient la note de Culling.
            try? context.catalog()?.adoptFileRatings([target.assetID: read], at: read.readAt ?? Date())
            if !grouped { context.showError(nil) }
        case let .refused(_, detail) where detail == DirectFileWriteExecution.unusableWriteGrant:
            // Slice 091 : signet perdu. Pas un échec : la note reste en attente dans Culling, l'avis propose de réparer.
            context.writeAccess.grantFailed(libraryID: target.libraryID)
            if let valeur { rememberUnwritten(target.assetID, valeur: valeur) }
            if let library = context.library(target.libraryID) {
                context.writeAccess.raise(.notes, library: library)
            }
        case let .refused(reason, detail):
            absorbGroupOutcome(target, reason: reason)
            recordFailure(
                assetID: target.assetID, valeur: valeur, reason: reason,
                detail: visibleDiagnostic(detail, libraryID: target.libraryID), announce: !grouped
            )
        case let .completed(reason, _, detail, keptBackup):
            let shown = visibleDiagnostic(detail, libraryID: target.libraryID)
            if let reason {
                absorbGroupOutcome(target, reason: reason)
                if !grouped {
                    context.showError(FileWriteCopy.blocked(
                        fileName: URL(fileURLWithPath: target.relativePath).lastPathComponent,
                        reason: reason, detail: shown, keptBackup: keptBackup
                    ))
                }
                if let shown { writeDiagnostics[target.assetID] = shown }
            } else {
                absorbGroupOutcome(target, reason: nil)
                if !grouped { context.showError(nil) }
            }
        }
        if grouped {
            groupWriteLedger?.pending -= 1
            if groupWriteLedger?.pending ?? 1 <= 0 { publishGroupLedger() }
        }
    }

    /// Un signet d'écriture qui ne s'ouvre plus fait réapparaître le choix de dossier. Le détail technique n'est pas ce marqueur.
    private func visibleDiagnostic(_ detail: String?, libraryID: Int64) -> String? {
        guard detail == DirectFileWriteExecution.unusableWriteGrant else {
            return HEICNoteL10n.localizedDiagnostic(detail) ?? detail
        }
        context.writeAccess.grantFailed(libraryID: libraryID)
        return nil
    }

    /// Reprend les notes déjà posées dans Culling. Ne redemande pas de les noter.
    /// Un fichier changé entre-temps, un format fermé ou une structure refusée n'est pas réécrit.
    func resumePending(in libraryID: Int64, excluding: Int64? = nil) {
        let waiting = notes.fileWrites.filter { id, record in
            guard id != excluding else { return false }
            let retryable = record.kind == .pending
                || deferredFileWrites.contains(id)
                || (record.kind == .failed && FileWriteCopy.retries(record.failureReason))
            guard retryable else { return false }
            guard let photo = context.photo(id), photo.libraryId == libraryID else { return false }
            return photo.state == .present && RatingFileWrite.extensionEcrivable(photo.fileExtension)
        }
        for id in waiting.keys {
            guard let valeur = localValue(for: id) else { continue }
            schedule(photoID: id, valeur: valeur)
        }
    }

    func rememberUnwritten(_ photoID: Int64, valeur: ValeurEcrite) {
        deferredFileWrites.insert(photoID)
        if notes.fileWrites[photoID]?.kind == .verified { return }
        rememberPendingWrite(photoID, valeur: valeur)
    }

    private func rememberPendingWrite(_ photoID: Int64, valeur: ValeurEcrite) {
        try? context.catalog()?.recordFileWrite(
            assetID: photoID, kind: .pending, failure: nil,
            stars: valeur.etoiles, requestedClear: valeur.etoiles == nil,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil,
            adoption: nil, imageToken: nil
        )
    }

    func scheduleGroup(ids: [Int64], valeur: ValeurEcrite, library: Bibliotheque) {
        var ledger = GroupWriteLedger()
        var ready: [(Int64, ValeurEcrite)] = []
        for id in ids {
            guard let photo = context.photo(id) else { continue }
            let title = URL(fileURLWithPath: photo.relativePath).lastPathComponent
            guard photo.state == .present else {
                ledger.missing.append(title)
                recordFailure(assetID: id, valeur: valeur, reason: .missing, announce: false)
                continue
            }
            guard RatingFileWrite.extensionEcrivable(photo.fileExtension) else {
                ledger.unsupported.append(title)
                recordFailure(assetID: id, valeur: valeur, reason: .formatRefused, announce: false)
                continue
            }
            ready.append((id, valeur))
        }
        guard !ready.isEmpty else {
            context.publishGroupBalance(ledger, false)
            return
        }
        guard context.notesWritable(library) else {
            // Slice 091 : l'accès manquant n'est pas un échec ; l'avis le dit, les notes restent dans Culling.
            for (id, valeur) in ready { rememberUnwritten(id, valeur: valeur) }
            context.publishGroupBalance(ledger, false)
            return
        }
        groupWriteLedger = ledger
        var queued = 0
        for (id, valeur) in ready where schedule(photoID: id, valeur: valeur) {
            queued += 1
        }
        groupWriteLedger?.pending = queued
        if queued == 0 { publishGroupLedger() }
    }

    private func absorbGroupOutcome(_ target: DirectFileTarget, reason: FileWriteFailure?) {
        guard groupWriteLedger != nil else { return }
        let title = URL(fileURLWithPath: target.relativePath).lastPathComponent
        if let reason { groupWriteLedger?.failed.append((title, reason)) }
        else { groupWriteLedger?.written.append(title) }
    }

    private func publishGroupLedger() {
        guard let ledger = groupWriteLedger else { return }
        groupWriteLedger = nil
        context.publishGroupBalance(ledger, ledger.failed.contains { FileWriteCopy.retries($0.1) })
    }

    func localValue(for photoID: Int64) -> ValeurEcrite? {
        if let stars = notes.ratings[photoID] { return ValeurEcrite(etoiles: stars.value) }
        if notes.ratingClears[photoID] != nil { return ValeurEcrite(etoiles: nil) }
        return nil
    }

    /// Écritures de notes encore en file, et celle qui attend avant le remplacement.
    func pendingWriteIDs(in libraryID: Int64) -> [Int64] {
        coordinator?.pendingWriteIDs(in: libraryID) ?? []
    }
}
