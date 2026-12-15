import CullingMedia
import Foundation

/// Politique d'analyse de la session (préférences) et services du coordinateur avec plafond de workers.
extension SemanticSearchSession {
    func loadPolicy() -> SemanticAnalysisPolicy {
        SemanticAnalysisPolicyStorage.load(from: preferences)
    }

    func savePolicy(_ policy: SemanticAnalysisPolicy) {
        SemanticAnalysisPolicyStorage.save(policy, to: preferences)
        scheduleAutoStartIfNeeded()
    }

    func setAutoAnalyzeEnabled(_ enabled: Bool) {
        var policy = loadPolicy()
        policy.autoAnalyzeEnabled = enabled
        savePolicy(policy)
    }

    func setSkipAnalysisOnBattery(_ enabled: Bool) {
        var policy = loadPolicy()
        policy.skipAnalysisOnBattery = enabled
        savePolicy(policy)
        tickSystemConditions()
    }

    func servicesWithPolicy(_ services: SemanticIndexingServices) -> SemanticIndexingServices {
        var configured = services
        let batteryPolicy = SemanticBatteryPolicyReader(preferences)
        configured.skipAnalysisOnBatteryForWorkerCap = { [batteryPolicy] in
            batteryPolicy.skipAnalysisOnBattery()
        }
        configured.makeWorkerCapMonitoring = { [systemConditionMonitoring] in
            systemConditionMonitoring
        }
        configured.onWorkerCapDecision = { [weak self] decision in
            Task { @MainActor [weak self] in
                self?.handleWorkerCapDecision(decision)
            }
        }
        return configured
    }
}
