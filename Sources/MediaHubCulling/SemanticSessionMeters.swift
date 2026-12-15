import CullingMedia
import Foundation

/// Débit de l'analyse et estimation de durée restante (slice 067 : sorti de la session).
@MainActor
final class SemanticThroughputMeter {
    private let tracker = SemanticThroughputTracker()
    private var lastRecordedDone = 0
    private(set) var eta: ContentSearchAnalysisETA = .unavailable
    private var task: Task<Void, Never>?

    var isTracking: Bool { task != nil }

    func reset() {
        lastRecordedDone = 0
        eta = .unavailable
        task?.cancel()
        task = Task { [tracker] in await tracker.reset() }
    }

    func note(done: Int, total: Int) {
        guard done > lastRecordedDone else { return }
        let delta = done - lastRecordedDone
        lastRecordedDone = done
        let pending = max(0, total - done)
        task?.cancel()
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            for _ in 0..<delta {
                await self.tracker.recordValidCommit()
            }
            let seconds = await self.tracker.estimatedRemainingSeconds(pending: pending)
            self.eta = ContentSearchAnalysisETA.from(estimatedSeconds: seconds)
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}

/// Compte à rebours affiché avant le démarrage automatique : un battement par seconde jusqu'à l'échéance.
@MainActor
final class SemanticAutoStartCountdown {
    private(set) var fireDate: Date?
    private(set) var tick = 0
    private var task: Task<Void, Never>?

    var isTicking: Bool { task != nil }

    func begin(fireDate: Date, clock: AutoStartClock) {
        self.fireDate = fireDate
        tick &+= 1
        task?.cancel()
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let now = clock.now()
                if now >= fireDate {
                    self.fireDate = nil
                    self.tick &+= 1
                    return
                }
                self.tick &+= 1
                let nextTick = min(fireDate, now.addingTimeInterval(1))
                try? await clock.sleep(until: nextTick)
            }
        }
    }

    func clear() {
        fireDate = nil
        task?.cancel()
        task = nil
        tick &+= 1
    }

    func secondsRemaining(clock: AutoStartClock) -> Int? {
        guard let fireDate else { return nil }
        let remaining = fireDate.timeIntervalSince(clock.now())
        guard remaining > 0 else { return 0 }
        return Int(ceil(remaining))
    }
}
