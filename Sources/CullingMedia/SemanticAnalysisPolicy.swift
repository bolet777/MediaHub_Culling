import Foundation

/// Raison d’un ralentissement ou d’une pause système (session courante).
public enum SystemThrottleReason: String, Sendable, Equatable, Codable {
    case thermalFair
    case thermalSerious
    case thermalCritical
    case batteryLow
    case batteryPowerSaving
    case batteryPolicy
    case higherPriorityWork
}

/// Préférences d’analyse en arrière-plan (slice 044).
public struct SemanticAnalysisPolicy: Equatable, Sendable {
    public var autoAnalyzeEnabled: Bool
    public var skipAnalysisOnBattery: Bool
    public var userPaused: Bool
    public var userPausedAt: Date?
    public var lastSystemThrottleReason: SystemThrottleReason?

    public init(
        autoAnalyzeEnabled: Bool = true,
        skipAnalysisOnBattery: Bool = false,
        userPaused: Bool = false,
        userPausedAt: Date? = nil,
        lastSystemThrottleReason: SystemThrottleReason? = nil
    ) {
        self.autoAnalyzeEnabled = autoAnalyzeEnabled
        self.skipAnalysisOnBattery = skipAnalysisOnBattery
        self.userPaused = userPaused
        self.userPausedAt = userPausedAt
        self.lastSystemThrottleReason = lastSystemThrottleReason
    }

    public static let `default` = SemanticAnalysisPolicy()
}

/// Persistance `UserDefaults` (clés globales application).
public enum SemanticAnalysisPolicyStorage {
    public static let autoAnalyzeKey = "semantic.autoAnalyze"
    public static let skipOnBatteryKey = "semantic.skipOnBattery"
    public static let userPausedKey = "semantic.userPaused"
    public static let userPausedAtKey = "semantic.userPausedAt"

    public static func load(from defaults: UserDefaults) -> SemanticAnalysisPolicy {
        let paused = defaults.object(forKey: userPausedKey) as? Bool ?? false
        let pausedAt: Date?
        if let interval = defaults.object(forKey: userPausedAtKey) as? TimeInterval {
            pausedAt = Date(timeIntervalSinceReferenceDate: interval)
        } else {
            pausedAt = nil
        }
        return SemanticAnalysisPolicy(
            autoAnalyzeEnabled: defaults.object(forKey: autoAnalyzeKey) as? Bool ?? true,
            skipAnalysisOnBattery: defaults.object(forKey: skipOnBatteryKey) as? Bool ?? false,
            userPaused: paused,
            userPausedAt: pausedAt,
            lastSystemThrottleReason: nil
        )
    }

    public static func save(_ policy: SemanticAnalysisPolicy, to defaults: UserDefaults) {
        defaults.set(policy.autoAnalyzeEnabled, forKey: autoAnalyzeKey)
        defaults.set(policy.skipAnalysisOnBattery, forKey: skipOnBatteryKey)
        defaults.set(policy.userPaused, forKey: userPausedKey)
        if let pausedAt = policy.userPausedAt {
            defaults.set(pausedAt.timeIntervalSinceReferenceDate, forKey: userPausedAtKey)
        } else {
            defaults.removeObject(forKey: userPausedAtKey)
        }
    }
}