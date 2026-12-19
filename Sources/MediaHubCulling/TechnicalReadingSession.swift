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

extension AppModel {
    func requestTechnicalReading() {
        if technicalJobIsAutomatic, technicalJob?.phase == .running {
            technicalGate?.cancel()
            technicalJob?.phase = .cancelled
        }
        clearAutomaticWait()
        let busy = technicalJob?.phase == .running && !technicalJobIsAutomatic
        if let refusal = TechnicalJobRules.validate(
            count: selection.count, busy: busy, libraryReadable: selectedRoot != nil
        ) {
            technicalNotice = TechnicalL10n.refusal(refusal)
            return
        }
        guard let root = selectedRoot else { return }
        technicalNotice = nil
        let photosByID = Dictionary(photos.map { ($0.id, $0) }, uniquingKeysWith: { current, _ in current })
        let items = selection.order.compactMap { id -> TechnicalWorkItem? in
            guard let photo = photosByID[id] else { return nil }
            return workItem(for: photo, root: root)
        }
        beginTechnicalReading(items: items, automatic: false)
    }

    func cancelTechnicalReading() {
        guard technicalJob?.phase == .running else { return }
        if technicalJobIsAutomatic {
            automaticSuppressedID = selectedPhotoID
        }
        clearAutomaticWait()
        technicalGate?.cancel()
        technicalJob?.phase = .cancelled
    }

    func abandonTechnicalReading() {
        clearAutomaticWait()
        automaticSuppressedID = nil
        technicalGate?.cancel()
        technicalJob = nil
        technicalNotice = nil
        technicalGate = nil
        technicalJobIsAutomatic = false
    }

    func isTechnicalWaiting(_ assetID: Int64) -> Bool {
        guard let job = technicalJob, job.phase == .running, job.libraryID == selectedLibraryID,
              let index = job.assetIDs.firstIndex(of: assetID) else { return false }
        return index >= job.done
    }

    /// Le bouton porte sur la sélection, pas sur la photo affichée.
    /// Une analyse automatique ne le bloque pas : le groupe explicite reste prioritaire.
    func technicalReadingAction() -> TechnicalReadingAction {
        let busy = technicalJob?.phase == .running && technicalJob?.libraryID == selectedLibraryID
            && !technicalJobIsAutomatic
        let ready = Set(technicalReadings.compactMap { id, record in record.state == .ready ? id : nil })
        return TechnicalReadingActionRules.action(selectedIDs: selection.order, readyIDs: ready, busy: busy)
    }

    func technicalPresentation(for photo: Photo) -> TechnicalPresentation {
        let fingerprint = technicalFingerprint(of: photo)
        return TechnicalPresentationBuilder.make(
            record: technicalReadings[photo.id], waiting: isTechnicalWaiting(photo.id),
            fileSize: fingerprint?.size, fileMTime: fingerprint?.mtime,
            acceptableParameterIDs: TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: photo.fileExtension)
        )
    }

    func technicalComparisonWarning() -> String? {
        let ids = [comparison.photoID(of: .left), comparison.photoID(of: .right)].compactMap { $0 }
        guard ids.count == 2 else { return nil }
        let records: [TechnicalRecord] = ids.compactMap { id in
            guard let photo = photos.first(where: { $0.id == id }),
                  let record = technicalReadings[id], record.state == .ready,
                  let fingerprint = technicalFingerprint(of: photo),
                  TechnicalJobRules.sameFile(
                    size: record.inputSize, mtime: record.inputMTime,
                    fileSize: fingerprint.size, fileMTime: fingerprint.mtime
                  )
            else { return nil }
            return record
        }
        guard records.count == 2 else { return nil }
        if TechnicalJobRules.differentConditions(
            (records[0].formulaID, records[0].parameterID),
            (records[1].formulaID, records[1].parameterID)
        ) {
            return TechnicalL10n.notComparable
        }
        return nil
    }

    private func noteTechnicalProgress(jobID: String, done: Int) {
        guard var job = technicalJob, job.jobID == jobID, job.phase == .running else { return }
        job.done = done
        technicalJob = job
    }

    private func finishTechnicalReading(jobID: String, end: TechnicalRunEnd) {
        guard var job = technicalJob, job.jobID == jobID else { return }
        let wasAutomatic = technicalJobIsAutomatic
        if job.phase == .running {
            job.phase = end == .cancelled ? .cancelled : .completed
            technicalJob = job
        }
        absorbTechnicalResults(assetIDs: job.assetIDs)
        if wasAutomatic, end == .completed,
           let id = job.assetIDs.first, id == selectedPhotoID,
           let photo = photos.first(where: { $0.id == id }),
           automaticDisposition(of: photo) == .schedule {
            automaticSuppressedID = id
        }
        technicalTask = nil
        technicalGate = nil
        technicalJobIsAutomatic = false
        if automaticDelayElapsed, automaticWaitID != nil {
            startScheduledAutomaticReading()
        } else if automaticWaitID == nil {
            scheduleAutomaticReading()
        }
    }

    /// Photo principale seulement, après 400 ms. Une lecture explicite vide l'attente et n'est pas annulée.
    func scheduleAutomaticReading() {
        clearAutomaticWait()
        let primary = selectedPhotoID
        if technicalJobIsAutomatic, technicalJob?.phase == .running, technicalJob?.assetIDs.first != primary {
            technicalGate?.cancel()
            technicalJob?.phase = .cancelled
        }
        if automaticSuppressedID != primary { automaticSuppressedID = nil }
        guard presentation.automaticTechnicalReading else { return }
        if technicalJob?.phase == .running, !technicalJobIsAutomatic { return }
        if technicalJobIsAutomatic, technicalJob?.phase == .running, technicalJob?.assetIDs.first == primary {
            return
        }
        if automaticSuppressedID == primary { return }
        guard let primary, let photo = photos.first(where: { $0.id == primary }), selectedRoot != nil else { return }
        guard automaticDisposition(of: photo) == .schedule else { return }
        automaticWaitID = primary
        let delay = automaticStabilizationNanoseconds
        automaticWaitTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                self.automaticDelayElapsed = true
                self.startScheduledAutomaticReading()
            }
        }
    }

    private func startScheduledAutomaticReading() {
        guard automaticDelayElapsed, let id = automaticWaitID, id == selectedPhotoID else { return }
        guard presentation.automaticTechnicalReading else { return }
        if technicalTask != nil || technicalJob?.phase == .running { return }
        guard let photo = photos.first(where: { $0.id == id }), let root = selectedRoot else { return }
        guard automaticDisposition(of: photo) == .schedule else {
            clearAutomaticWait()
            return
        }
        let item = workItem(for: photo, root: root)
        clearAutomaticWait()
        beginTechnicalReading(items: [item], automatic: true)
    }

    private func beginTechnicalReading(items: [TechnicalWorkItem], automatic: Bool) {
        guard let catalog, let libraryID = selectedLibraryID, !items.isEmpty else { return }
        let jobID = UUID().uuidString
        let gate = TechnicalRunGate()
        let measure = technicalMeasureHook ?? { try TechnicalReading.measure(file: $0) }
        let assetID = items[0].assetID
        technicalGate = gate
        technicalJobIsAutomatic = automatic
        technicalJob = TechnicalJobStatus(
            jobID: jobID, libraryID: libraryID, assetIDs: items.map(\.assetID), done: 0, phase: .running
        )
        technicalTask = Task { [weak self] in
            if automatic {
                while !gate.isCancelled {
                    let busy = await MainActor.run { self?.viewerIsDecoding(assetID) == true }
                    if busy != true { break }
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
            }
            if gate.isCancelled {
                await MainActor.run { self?.finishTechnicalReading(jobID: jobID, end: .cancelled) }
                return
            }
            let end = await TechnicalRunner.run(
                jobID: jobID, libraryID: libraryID, items: items, catalog: catalog,
                measure: measure,
                isCancelled: { gate.isCancelled },
                onStored: { done in
                    Task { @MainActor in self?.noteTechnicalProgress(jobID: jobID, done: done) }
                },
                store: { record in gate.store(record, in: catalog) }
            )
            await MainActor.run { self?.finishTechnicalReading(jobID: jobID, end: end) }
        }
    }

    func clearAutomaticWait() {
        automaticWaitTask?.cancel()
        automaticWaitTask = nil
        automaticWaitID = nil
        automaticDelayElapsed = false
    }

    private func automaticDisposition(of photo: Photo) -> TechnicalAutomaticRules.Disposition {
        let fingerprint = technicalFingerprint(of: photo)
        return TechnicalAutomaticRules.disposition(
            record: technicalReadings[photo.id],
            catalogSize: photo.byteSize,
            catalogMTime: photo.modifiedAt.timeIntervalSince1970,
            fileSize: fingerprint?.size,
            fileMTime: fingerprint?.mtime,
            acceptableParameterIDs: TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: photo.fileExtension)
        )
    }

    private func workItem(for photo: Photo, root: URL) -> TechnicalWorkItem {
        TechnicalWorkItem(
            assetID: photo.id, relativePath: photo.relativePath,
            fileURL: root.appendingPathComponent(photo.relativePath),
            byteSize: photo.byteSize, modifiedAt: photo.modifiedAt.timeIntervalSince1970
        )
    }

    private func viewerIsDecoding(_ assetID: Int64) -> Bool {
        let loading: (ViewerController) -> Bool = { viewer in
            guard viewer.photoID == assetID else { return false }
            if case .loading = viewer.fitStatus { return true }
            if case .loading = viewer.fullStatus { return true }
            return false
        }
        if isComparing { return loading(comparison.activeViewer) }
        if isViewerOpen { return loading(viewer) }
        return false
    }

    private func absorbTechnicalResults(assetIDs: [Int64]) {
        guard let catalog else { return }
        for id in assetIDs {
            if let record = try? catalog.technicalReading(forPhoto: id) {
                integrateTechnicalReading(record)
            }
        }
    }

    private func technicalFingerprint(of photo: Photo) -> (size: Int64, mtime: TimeInterval)? {
        guard let root = selectedRoot else {
            return (photo.byteSize, photo.modifiedAt.timeIntervalSince1970)
        }
        let url = root.appendingPathComponent(photo.relativePath)
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = values.fileSize, let date = values.contentModificationDate
        else { return nil }
        return (Int64(size), date.timeIntervalSince1970)
    }
}
