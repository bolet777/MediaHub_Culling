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
}

extension AppModel {
    func requestTechnicalReading() {
        let busy = technicalJob?.phase == .running
        if let refusal = TechnicalJobRules.validate(
            count: selection.count, busy: busy, libraryReadable: selectedRoot != nil
        ) {
            technicalNotice = TechnicalCopy.refusal(refusal)
            return
        }
        guard let catalog, let libraryID = selectedLibraryID, let root = selectedRoot else { return }
        technicalNotice = nil
        let photosByID = Dictionary(photos.map { ($0.id, $0) }, uniquingKeysWith: { current, _ in current })
        let items = selection.order.compactMap { id -> TechnicalWorkItem? in
            guard let photo = photosByID[id] else { return nil }
            return TechnicalWorkItem(
                assetID: photo.id, relativePath: photo.relativePath,
                fileURL: root.appendingPathComponent(photo.relativePath),
                byteSize: photo.byteSize, modifiedAt: photo.modifiedAt.timeIntervalSince1970
            )
        }
        let jobID = UUID().uuidString
        let gate = TechnicalRunGate()
        technicalGate = gate
        technicalJob = TechnicalJobStatus(
            jobID: jobID, libraryID: libraryID, assetIDs: items.map(\.assetID), done: 0, phase: .running
        )
        technicalTask = Task { [weak self] in
            let end = await TechnicalRunner.run(
                jobID: jobID, libraryID: libraryID, items: items, catalog: catalog,
                isCancelled: { gate.isCancelled },
                onStored: { done in
                    Task { @MainActor in self?.noteTechnicalProgress(jobID: jobID, done: done) }
                }
            )
            await MainActor.run { self?.finishTechnicalReading(jobID: jobID, end: end) }
        }
    }

    func cancelTechnicalReading() {
        guard technicalJob?.phase == .running else { return }
        technicalGate?.cancel()
        technicalJob?.phase = .cancelled
    }

    func abandonTechnicalReading() {
        technicalGate?.cancel()
        technicalJob = nil
        technicalNotice = nil
        technicalGate = nil
    }

    func isTechnicalWaiting(_ assetID: Int64) -> Bool {
        guard let job = technicalJob, job.phase == .running, job.libraryID == selectedLibraryID,
              let index = job.assetIDs.firstIndex(of: assetID) else { return false }
        return index >= job.done
    }

    /// Le bouton porte sur la sélection, pas sur la photo affichée.
    func technicalReadingAction() -> TechnicalReadingAction {
        let busy = technicalJob?.phase == .running && technicalJob?.libraryID == selectedLibraryID
        let ready = Set(technicalReadings.compactMap { id, record in record.state == .ready ? id : nil })
        return TechnicalReadingActionRules.action(selectedIDs: selection.order, readyIDs: ready, busy: busy)
    }

    func technicalPresentation(for photo: Photo) -> TechnicalPresentation {
        let fingerprint = technicalFingerprint(of: photo)
        return TechnicalPresentationBuilder.make(
            record: technicalReadings[photo.id], waiting: isTechnicalWaiting(photo.id),
            fileSize: fingerprint?.size, fileMTime: fingerprint?.mtime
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
            return TechnicalCopy.notComparable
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
        if job.phase == .running {
            job.phase = end == .cancelled ? .cancelled : .completed
            technicalJob = job
        }
        technicalTask = nil
        technicalGate = nil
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
