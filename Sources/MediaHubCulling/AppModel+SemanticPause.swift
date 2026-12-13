import CullingMedia
import Foundation

extension AppModel {
    static let semanticSystemAutoResumeDelaySeconds: TimeInterval = 30

    func pauseSemanticAnalysis() {
        var policy = loadSemanticAnalysisPolicy()
        guard !policy.userPaused else { return }
        policy.userPaused = true
        policy.userPausedAt = Date()
        saveSemanticAnalysisPolicy(policy)
        cancelSemanticAutoStartSchedule()
        cancelSemanticSystemAutoResume()
        pauseSemanticThroughputTracking()
        guard semanticRunToken != nil else { return }
        semanticCooperativePauseRequestedByUser = true
        Task { await SemanticIndexingCooperativePause.shared.requestPause() }
    }

    func resumeSemanticAnalysis() {
        var policy = loadSemanticAnalysisPolicy()
        guard policy.userPaused else { return }
        policy.userPaused = false
        policy.userPausedAt = nil
        saveSemanticAnalysisPolicy(policy)
        semanticSystemPauseReason = nil
        semanticForceResumeDespiteSystem = false
        SemanticForceResumeHolder.shared.set(false)
        startSemanticIndexing(clearingUserPause: false)
    }

    func resumeSemanticAnalysisDespiteSystemConditions() {
        guard !loadSemanticAnalysisPolicy().userPaused else { return }
        semanticForceResumeDespiteSystem = true
        SemanticForceResumeHolder.shared.set(true)
        semanticSystemPauseReason = nil
        cancelSemanticSystemAutoResume()
        startSemanticIndexing(clearingUserPause: false)
    }

    func requestResumeSemanticAnalysisDespiteSystemConditions() {
        isSemanticResumeDespiteSystemConfirmationPresented = true
    }

    func confirmResumeSemanticAnalysisDespiteSystemConditions() {
        isSemanticResumeDespiteSystemConfirmationPresented = false
        resumeSemanticAnalysisDespiteSystemConditions()
    }

    func cancelResumeDespiteSystemConfirmation() {
        isSemanticResumeDespiteSystemConfirmationPresented = false
    }

    func setSemanticSkipAnalysisOnBattery(_ enabled: Bool) {
        var policy = loadSemanticAnalysisPolicy()
        policy.skipAnalysisOnBattery = enabled
        saveSemanticAnalysisPolicy(policy)
        tickSemanticSystemConditions()
    }

    func startSemanticSystemConditionMonitoring() {
        semanticSystemMonitorTask?.cancel()
        semanticSystemMonitorTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.tickSemanticSystemConditions()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    func cancelSemanticSystemAutoResume() {
        semanticSystemAutoResumeTask?.cancel()
        semanticSystemAutoResumeTask = nil
    }

    func handleSemanticWorkerCapDecision(_ decision: SemanticWorkerCapDecision) {
        semanticLastWorkerCapDecision = decision
        let previousReason = semanticSystemThrottleReason
        if decision.shouldPause {
            semanticSystemThrottleReason = nil
            if semanticForceResumeDespiteSystem {
                semanticSystemThrottleReason = decision.throttleReason
                return
            }
            if semanticRunToken != nil {
                Task { await SemanticIndexingCooperativePause.shared.requestPause() }
            } else {
                semanticSystemPauseReason = decision.throttleReason
            }
        } else {
            semanticSystemThrottleReason = decision.throttleReason
            if semanticRunToken == nil {
                semanticSystemPauseReason = nil
                scheduleSemanticSystemAutoResumeIfNeeded()
            }
        }
        if decision.throttleReason != previousReason {
            semanticForceResumeDespiteSystem = false
            SemanticForceResumeHolder.shared.set(false)
        }
    }

    func tickSemanticSystemConditions() {
        let policy = loadSemanticAnalysisPolicy()
        let snapshot = semanticSystemConditionMonitoring.snapshot()
        let decision = SemanticWorkerCapPolicy.evaluate(
            snapshot: snapshot,
            skipAnalysisOnBattery: policy.skipAnalysisOnBattery
        )
        handleSemanticWorkerCapDecision(decision)
    }

    func scheduleSemanticSystemAutoResumeIfNeeded() {
        cancelSemanticSystemAutoResume()
        guard !loadSemanticAnalysisPolicy().userPaused else { return }
        guard semanticSystemPauseReason != nil else { return }
        guard semanticRunToken == nil else { return }
        let policy = loadSemanticAnalysisPolicy()
        let snapshot = semanticSystemConditionMonitoring.snapshot()
        let decision = SemanticWorkerCapPolicy.evaluate(
            snapshot: snapshot,
            skipAnalysisOnBattery: policy.skipAnalysisOnBattery
        )
        guard !decision.shouldPause else { return }
        let delay = testingSemanticSystemAutoResumeDelay ?? Self.semanticSystemAutoResumeDelaySeconds
        let clock = testingSemanticAutoStartClock ?? LiveAutoStartClock()
        semanticSystemAutoResumeTask = Task { @MainActor [weak self] in
            let target = clock.now().addingTimeInterval(delay)
            try? await clock.sleep(until: target)
            guard let self, !Task.isCancelled else { return }
            self.semanticSystemAutoResumeFireIfNeeded()
        }
    }

    private func semanticSystemAutoResumeFireIfNeeded() {
        semanticSystemAutoResumeTask = nil
        guard !loadSemanticAnalysisPolicy().userPaused else { return }
        guard semanticRunToken == nil else { return }
        guard semanticSystemPauseReason != nil else { return }
        let policy = loadSemanticAnalysisPolicy()
        let decision = SemanticWorkerCapPolicy.evaluate(
            snapshot: semanticSystemConditionMonitoring.snapshot(),
            skipAnalysisOnBattery: policy.skipAnalysisOnBattery
        )
        guard !decision.shouldPause else { return }
        semanticSystemPauseReason = nil
        startSemanticIndexing(clearingUserPause: false)
    }

    func semanticIndexingDidFinishCancelled() {
        if semanticCooperativePauseRequestedByUser {
            semanticCooperativePauseRequestedByUser = false
            pauseSemanticThroughputTracking()
            return
        }
        if let reason = semanticLastWorkerCapDecision?.throttleReason,
           semanticLastWorkerCapDecision?.shouldPause == true
        {
            semanticSystemPauseReason = reason
            pauseSemanticThroughputTracking()
            scheduleSemanticSystemAutoResumeIfNeeded()
        }
    }
}