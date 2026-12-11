import CullingCore
import CullingMedia
import Foundation

/// `UserDefaults` est thread-safe (Foundation) mais pas `Sendable`.
/// La closure de plafond de workers est invoquée hors du MainActor.
private struct SemanticBatteryPolicyReader: @unchecked Sendable {
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
    }

    func skipAnalysisOnBattery() -> Bool {
        SemanticAnalysisPolicyStorage.load(from: defaults).skipAnalysisOnBattery
    }
}

extension AppModel {
    static let semanticAutoStartDelaySeconds: TimeInterval = 45

    func semanticIndexingServicesWithPolicy(_ services: SemanticIndexingServices) -> SemanticIndexingServices {
        var configured = services
        let batteryPolicy = SemanticBatteryPolicyReader(preferences)
        configured.skipAnalysisOnBatteryForWorkerCap = { [batteryPolicy] in
            batteryPolicy.skipAnalysisOnBattery()
        }
        configured.makeWorkerCapMonitoring = { [semanticSystemConditionMonitoring] in
            semanticSystemConditionMonitoring
        }
        configured.onWorkerCapDecision = { [weak self] decision in
            Task { @MainActor [weak self] in
                self?.handleSemanticWorkerCapDecision(decision)
            }
        }
        return configured
    }

    func loadSemanticAnalysisPolicy() -> SemanticAnalysisPolicy {
        SemanticAnalysisPolicyStorage.load(from: preferences)
    }

    func saveSemanticAnalysisPolicy(_ policy: SemanticAnalysisPolicy) {
        SemanticAnalysisPolicyStorage.save(policy, to: preferences)
        scheduleSemanticAutoStartIfNeeded()
    }

    func setSemanticAutoAnalyzeEnabled(_ enabled: Bool) {
        var policy = loadSemanticAnalysisPolicy()
        policy.autoAnalyzeEnabled = enabled
        saveSemanticAnalysisPolicy(policy)
    }

    /// Replannifie le délai si les préconditions sont réunies (contrat démarrage auto 044).
    func scheduleSemanticAutoStartIfNeeded() {
        cancelSemanticAutoStartSchedule()
        guard fatalError == nil else { return }
        let policy = loadSemanticAnalysisPolicy()
        guard policy.autoAnalyzeEnabled, !policy.userPaused else { return }
        guard semanticRunToken == nil else { return }
        guard let libraryID = selectedLibraryID,
              let catalog,
              let library = try? catalog.library(id: libraryID),
              library.state == .online
        else { return }

        guard isSemanticModelReadyForIndexing() else { return }

        let vectorSpace = semanticServices.configuration.activeVectorSpace
        let token = UUID()
        semanticAutoStartScheduleToken = token
        let delay = testingSemanticAutoStartDelay ?? Self.semanticAutoStartDelaySeconds
        let clock = testingSemanticAutoStartClock ?? LiveAutoStartClock()
        let fireDate = clock.now().addingTimeInterval(delay)
        beginSemanticAutoStartCountdownUI(fireDate: fireDate, clock: clock)

        semanticAutoStartTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let target = clock.now().addingTimeInterval(delay)
            do {
                try await clock.sleep(until: target)
            } catch {
                return
            }
            await self.semanticAutoStartFireIfScheduled(token: token, libraryID: libraryID, vectorSpace: vectorSpace)
        }
    }

    func cancelSemanticAutoStartSchedule() {
        semanticAutoStartTask?.cancel()
        semanticAutoStartTask = nil
        semanticAutoStartScheduleToken = nil
        clearSemanticAutoStartCountdownUI()
    }

    private func isSemanticModelReadyForIndexing() -> Bool {
        if semanticServices.configuration.activeVectorSpace.isSimulated { return true }
        if case .ready = contentSearchModelAvailability { return true }
        if case .ready = semanticModelReadiness { return true }
        return false
    }

    private func semanticAutoStartFireIfScheduled(
        token: UUID,
        libraryID: Int64,
        vectorSpace: SemanticVectorSpace
    ) async {
        guard semanticAutoStartScheduleToken == token else { return }
        testingSemanticAutoStartDidFire = true
        semanticAutoStartTask = nil
        semanticAutoStartScheduleToken = nil

        let policy = loadSemanticAnalysisPolicy()
        guard policy.autoAnalyzeEnabled, !policy.userPaused else { return }
        guard semanticRunToken == nil else { return }
        guard libraryID == selectedLibraryID else { return }
        guard let catalog, let library = try? catalog.library(id: libraryID), library.state == .online else { return }
        guard isSemanticModelReadyForIndexing() else { return }
        guard await !BackgroundWorkAdmission.shared.hasHigherPriorityWork() else {
            scheduleSemanticAutoStartIfNeeded()
            return
        }

        let hasWork: Bool
        do {
            hasWork = try SemanticIndexingPendingWork.hasPendingEncoding(
                catalog: catalog,
                library: library,
                vectorSpace: vectorSpace
            )
        } catch {
            return
        }
        guard hasWork else { return }
        startSemanticIndexing(libraryID: libraryID)
    }

    func semanticAutoStartNoteLibraryDisplayedChanged() {
        cancelSemanticAutoStartSchedule()
        scheduleSemanticAutoStartIfNeeded()
    }

    func semanticAutoStartNoteDiscoveryOrKeywordsEnded() {
        scheduleSemanticAutoStartIfNeeded()
    }

    func semanticAutoStartNoteModelReadinessChanged() {
        scheduleSemanticAutoStartIfNeeded()
    }
}