import CullingMedia
import Foundation

extension AppModel {
    func resetSemanticThroughputTracking() {
        semanticThroughputLastRecordedDone = 0
        semanticThroughputCachedETA = .unavailable
        semanticThroughputTrackTask?.cancel()
        semanticThroughputTrackTask = Task { await semanticThroughputTracker.reset() }
    }

    func pauseSemanticThroughputTracking() {
        resetSemanticThroughputTracking()
    }

    func noteSemanticThroughputProgress(done: Int, total: Int) {
        guard done > semanticThroughputLastRecordedDone else { return }
        let delta = done - semanticThroughputLastRecordedDone
        semanticThroughputLastRecordedDone = done
        let pending = max(0, total - done)
        semanticThroughputTrackTask?.cancel()
        semanticThroughputTrackTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for _ in 0..<delta {
                await self.semanticThroughputTracker.recordValidCommit()
            }
            let seconds = await self.semanticThroughputTracker.estimatedRemainingSeconds(pending: pending)
            self.semanticThroughputCachedETA = ContentSearchAnalysisETA.from(estimatedSeconds: seconds)
        }
    }

    func semanticAutoStartCountdownSeconds() -> Int? {
        guard semanticAutoStartScheduleToken != nil, let fire = semanticAutoStartScheduledFireDate else { return nil }
        let clock = testingSemanticAutoStartClock ?? LiveAutoStartClock()
        let remaining = fire.timeIntervalSince(clock.now())
        guard remaining > 0 else { return 0 }
        return Int(ceil(remaining))
    }

    func beginSemanticAutoStartCountdownUI(fireDate: Date, clock: AutoStartClock) {
        semanticAutoStartScheduledFireDate = fireDate
        semanticAutoStartCountdownTick &+= 1
        semanticAutoStartCountdownTask?.cancel()
        semanticAutoStartCountdownTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let now = clock.now()
                if now >= fireDate {
                    self.semanticAutoStartScheduledFireDate = nil
                    self.semanticAutoStartCountdownTick &+= 1
                    return
                }
                self.semanticAutoStartCountdownTick &+= 1
                let nextTick = min(fireDate, now.addingTimeInterval(1))
                try? await clock.sleep(until: nextTick)
            }
        }
    }

    func clearSemanticAutoStartCountdownUI() {
        semanticAutoStartScheduledFireDate = nil
        semanticAutoStartCountdownTask?.cancel()
        semanticAutoStartCountdownTask = nil
        semanticAutoStartCountdownTick &+= 1
    }

    func cancelSemanticAutoStartFromUser() {
        var policy = loadSemanticAnalysisPolicy()
        policy.autoAnalyzeEnabled = false
        saveSemanticAnalysisPolicy(policy)
        clearSemanticAutoStartCountdownUI()
        cancelSemanticAutoStartSchedule()
    }
}