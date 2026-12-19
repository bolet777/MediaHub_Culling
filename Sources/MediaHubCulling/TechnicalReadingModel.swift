import Combine
import CullingCore
import CullingMedia
import Foundation

/// Lecture technique de la bibliothèque affichée : lectures enregistrées, demande explicite ou automatique,
/// attente de stabilisation, refus. Lit l'app par son contexte, n'écrit que la table technique du catalogue.
@MainActor
final class TechnicalReadingModel: ObservableObject {
    /// Ce que la lecture technique lit de l'app, sans jamais l'écrire.
    struct Context {
        var libraryID: @MainActor () -> Int64?
        var primaryID: @MainActor () -> Int64?
        /// Ordre de la sélection : le groupe d'une demande explicite.
        var selectedIDs: @MainActor () -> [Int64]
        var photos: @MainActor () -> [Photo]
        var root: @MainActor () -> URL?
        var catalog: @MainActor () -> Catalog?
        var automaticEnabled: @MainActor () -> Bool
        var viewerIsDecoding: @MainActor (Int64) -> Bool

        static let detached = Context(
            libraryID: { nil }, primaryID: { nil }, selectedIDs: { [] }, photos: { [] },
            root: { nil }, catalog: { nil }, automaticEnabled: { false }, viewerIsDecoding: { _ in false }
        )
    }

    /// Lectures techniques de la bibliothèque affichée, séparées des décisions.
    @Published private(set) var readings: [Int64: TechnicalRecord] = [:]
    /// Demande en cours ou tout juste terminée. `nil` : aucune. Elle ne reprend pas au relancement.
    @Published var job: TechnicalJobStatus?
    /// Refus d'une demande qui n'a pas démarré.
    @Published private(set) var notice: String?
    private(set) var isAutomaticJob = false
    /// Remplace la mesure réelle dans les tests. Nil : `TechnicalReading.measure`.
    var measureHook: (@Sendable (URL) throws -> TechnicalReading.Indicators)?
    var stabilizationNanoseconds: UInt64 = TechnicalAutomaticRules.stabilizationNanoseconds

    private var context = Context.detached
    private var subscription: CatalogSubscription?
    private var task: Task<Void, Never>?
    private var gate: TechnicalRunGate?
    private var automaticWaitTask: Task<Void, Never>?
    private var automaticWaitID: Int64?
    private var automaticDelayElapsed = false
    /// Photo dont l'automatisme vient d'être annulé : pas de relance tant que la principale ne change pas.
    private var automaticSuppressedID: Int64?

    /// Une fois, à la création de l'app.
    func connect(_ context: Context) {
        self.context = context
    }

    func observe(catalog: Catalog, libraryID: Int64) {
        subscription = catalog.observeTechnicalReadings(inLibrary: libraryID) { [weak self] readings in
            guard let self, self.context.libraryID() == libraryID else { return }
            self.readings = readings
        }
    }

    func stopObserving() {
        subscription = nil
    }

    func clearReadings() {
        readings = [:]
    }

    /// Coupe ou reprend le calcul à la sélection. Les lectures déjà enregistrées restent.
    /// Une demande explicite en cours n'est pas annulée.
    func automaticSettingChanged(_ enabled: Bool) {
        if enabled {
            automaticSuppressedID = nil
            scheduleAutomatic()
        } else {
            clearAutomaticWait()
            if isAutomaticJob, job?.phase == .running {
                gate?.cancel()
                job?.phase = .cancelled
            }
        }
    }

    func request() {
        if isAutomaticJob, job?.phase == .running {
            gate?.cancel()
            job?.phase = .cancelled
        }
        clearAutomaticWait()
        let busy = job?.phase == .running && !isAutomaticJob
        if let refusal = TechnicalJobRules.validate(
            count: context.selectedIDs().count, busy: busy, libraryReadable: context.root() != nil
        ) {
            notice = TechnicalL10n.refusal(refusal)
            return
        }
        guard let root = context.root() else { return }
        notice = nil
        let photosByID = Dictionary(context.photos().map { ($0.id, $0) }, uniquingKeysWith: { current, _ in current })
        let items = context.selectedIDs().compactMap { id -> TechnicalWorkItem? in
            guard let photo = photosByID[id] else { return nil }
            return workItem(for: photo, root: root)
        }
        beginTechnicalReading(items: items, automatic: false)
    }

    func cancel() {
        guard job?.phase == .running else { return }
        if isAutomaticJob {
            automaticSuppressedID = context.primaryID()
        }
        clearAutomaticWait()
        gate?.cancel()
        job?.phase = .cancelled
    }

    func abandon() {
        clearAutomaticWait()
        automaticSuppressedID = nil
        gate?.cancel()
        job = nil
        notice = nil
        gate = nil
        isAutomaticJob = false
    }

    func isWaiting(_ assetID: Int64) -> Bool {
        guard let job = self.job, job.phase == .running, job.libraryID == context.libraryID(),
              let index = job.assetIDs.firstIndex(of: assetID) else { return false }
        return index >= job.done
    }

    /// Le bouton porte sur la sélection, pas sur la photo affichée.
    /// Une analyse automatique ne le bloque pas : le groupe explicite reste prioritaire.
    func action() -> TechnicalReadingAction {
        let busy = job?.phase == .running && job?.libraryID == context.libraryID()
            && !isAutomaticJob
        let ready = Set(readings.compactMap { id, record in record.state == .ready ? id : nil })
        return TechnicalReadingActionRules.action(selectedIDs: context.selectedIDs(), readyIDs: ready, busy: busy)
    }

    func presentation(for photo: Photo) -> TechnicalPresentation {
        let fingerprint = technicalFingerprint(of: photo)
        return TechnicalPresentationBuilder.make(
            record: readings[photo.id], waiting: isWaiting(photo.id),
            fileSize: fingerprint?.size, fileMTime: fingerprint?.mtime,
            acceptableParameterIDs: TechnicalAutomaticRules.acceptableParameterIDs(fileExtension: photo.fileExtension)
        )
    }

    /// `ids` : les photos présentes dans la comparaison, gauche puis droite.
    func comparisonWarning(between ids: [Int64]) -> String? {
        guard ids.count == 2 else { return nil }
        let records: [TechnicalRecord] = ids.compactMap { id in
            guard let photo = context.photos().first(where: { $0.id == id }),
                  let record = readings[id], record.state == .ready,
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
        guard var job = self.job, job.jobID == jobID, job.phase == .running else { return }
        job.done = done
        self.job = job
    }

    private func finishTechnicalReading(jobID: String, end: TechnicalRunEnd) {
        guard var job = self.job, job.jobID == jobID else { return }
        let wasAutomatic = isAutomaticJob
        if job.phase == .running {
            job.phase = end == .cancelled ? .cancelled : .completed
            self.job = job
        }
        absorbTechnicalResults(assetIDs: job.assetIDs)
        if wasAutomatic, end == .completed,
           let id = job.assetIDs.first, id == context.primaryID(),
           let photo = context.photos().first(where: { $0.id == id }),
           automaticDisposition(of: photo) == .schedule {
            automaticSuppressedID = id
        }
        task = nil
        gate = nil
        isAutomaticJob = false
        if automaticDelayElapsed, automaticWaitID != nil {
            startScheduledAutomaticReading()
        } else if automaticWaitID == nil {
            scheduleAutomatic()
        }
    }

    /// Photo principale seulement, après 400 ms. Une lecture explicite vide l'attente et n'est pas annulée.
    func scheduleAutomatic() {
        clearAutomaticWait()
        let primary = context.primaryID()
        if isAutomaticJob, job?.phase == .running, job?.assetIDs.first != primary {
            gate?.cancel()
            job?.phase = .cancelled
        }
        if automaticSuppressedID != primary { automaticSuppressedID = nil }
        guard context.automaticEnabled() else { return }
        if job?.phase == .running, !isAutomaticJob { return }
        if isAutomaticJob, job?.phase == .running, job?.assetIDs.first == primary {
            return
        }
        if automaticSuppressedID == primary { return }
        guard let primary, let photo = context.photos().first(where: { $0.id == primary }), context.root() != nil else { return }
        guard automaticDisposition(of: photo) == .schedule else { return }
        automaticWaitID = primary
        let delay = stabilizationNanoseconds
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
        guard automaticDelayElapsed, let id = automaticWaitID, id == context.primaryID() else { return }
        guard context.automaticEnabled() else { return }
        if task != nil || job?.phase == .running { return }
        guard let photo = context.photos().first(where: { $0.id == id }), let root = context.root() else { return }
        guard automaticDisposition(of: photo) == .schedule else {
            clearAutomaticWait()
            return
        }
        let item = workItem(for: photo, root: root)
        clearAutomaticWait()
        beginTechnicalReading(items: [item], automatic: true)
    }

    private func beginTechnicalReading(items: [TechnicalWorkItem], automatic: Bool) {
        guard let catalog = context.catalog(), let libraryID = context.libraryID(), !items.isEmpty else { return }
        let jobID = UUID().uuidString
        let gate = TechnicalRunGate()
        let measure = measureHook ?? { try TechnicalReading.measure(file: $0) }
        let assetID = items[0].assetID
        self.gate = gate
        isAutomaticJob = automatic
        job = TechnicalJobStatus(
            jobID: jobID, libraryID: libraryID, assetIDs: items.map(\.assetID), done: 0, phase: .running
        )
        task = Task { [weak self] in
            if automatic {
                while !gate.isCancelled {
                    let busy = await MainActor.run { self?.context.viewerIsDecoding(assetID) == true }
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

    private func clearAutomaticWait() {
        automaticWaitTask?.cancel()
        automaticWaitTask = nil
        automaticWaitID = nil
        automaticDelayElapsed = false
    }

    private func automaticDisposition(of photo: Photo) -> TechnicalAutomaticRules.Disposition {
        let fingerprint = technicalFingerprint(of: photo)
        return TechnicalAutomaticRules.disposition(
            record: readings[photo.id],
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

    private func integrate(_ record: TechnicalRecord) {
        guard record.libraryID == context.libraryID() else { return }
        readings[record.assetID] = record
    }

    private func absorbTechnicalResults(assetIDs: [Int64]) {
        guard let catalog = context.catalog() else { return }
        for id in assetIDs {
            if let record = try? catalog.technicalReading(forPhoto: id) {
                integrate(record)
            }
        }
    }

    private func technicalFingerprint(of photo: Photo) -> (size: Int64, mtime: TimeInterval)? {
        guard let root = context.root() else {
            return (photo.byteSize, photo.modifiedAt.timeIntervalSince1970)
        }
        let url = root.appendingPathComponent(photo.relativePath)
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = values.fileSize, let date = values.contentModificationDate
        else { return nil }
        return (Int64(size), date.timeIntervalSince1970)
    }
}
