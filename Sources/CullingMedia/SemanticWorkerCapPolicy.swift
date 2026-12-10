import Foundation

/// Décision de plafond workers (slice 044, contrat thermique / batterie).
public struct SemanticWorkerCapDecision: Equatable, Sendable {
    public var maxWorkers: Int
    public var shouldPause: Bool
    public var throttleReason: SystemThrottleReason?

    public init(maxWorkers: Int, shouldPause: Bool, throttleReason: SystemThrottleReason?) {
        self.maxWorkers = maxWorkers
        self.shouldPause = shouldPause
        self.throttleReason = throttleReason
    }
}

public enum SemanticWorkerCapPolicy {
    public static let lowBatteryPercentThreshold = 20

  /// `skipAnalysisOnBattery` : réglage « Ne pas analyser sur batterie » (défaut false).
    public static func evaluate(
        snapshot: SystemConditionSnapshot,
        skipAnalysisOnBattery: Bool,
        baseCap: Int = SemanticEncodingConcurrency.productionWorkerCount()
    ) -> SemanticWorkerCapDecision {
        evaluate(
            thermalState: snapshot.thermalState,
            isOnACPower: snapshot.isOnACPower,
            batteryLevelPercent: snapshot.batteryLevelPercent,
            isLowPowerModeEnabled: snapshot.isLowPowerModeEnabled,
            skipAnalysisOnBattery: skipAnalysisOnBattery,
            baseCap: baseCap
        )
    }

    public static func evaluate(
        thermalState: ProcessInfo.ThermalState,
        power: PowerStateProviding,
        skipAnalysisOnBattery: Bool,
        baseCap: Int = SemanticEncodingConcurrency.productionWorkerCount()
    ) -> SemanticWorkerCapDecision {
        evaluate(
            thermalState: thermalState,
            isOnACPower: power.isOnACPower,
            batteryLevelPercent: power.batteryLevelPercent,
            isLowPowerModeEnabled: power.isLowPowerModeEnabled,
            skipAnalysisOnBattery: skipAnalysisOnBattery,
            baseCap: baseCap
        )
    }

    private static func evaluate(
        thermalState: ProcessInfo.ThermalState,
        isOnACPower: Bool,
        batteryLevelPercent: Int?,
        isLowPowerModeEnabled: Bool,
        skipAnalysisOnBattery: Bool,
        baseCap: Int
    ) -> SemanticWorkerCapDecision {
        let cappedBase = max(1, min(baseCap, SemanticEncodingConcurrency.productionWorkerCount()))

        if isLowPowerModeEnabled {
            return SemanticWorkerCapDecision(maxWorkers: 0, shouldPause: true, throttleReason: .batteryPowerSaving)
        }

        if !isOnACPower {
            if skipAnalysisOnBattery {
                return SemanticWorkerCapDecision(maxWorkers: 0, shouldPause: true, throttleReason: .batteryPolicy)
            }
            if let level = batteryLevelPercent, level <= lowBatteryPercentThreshold {
                return SemanticWorkerCapDecision(maxWorkers: 0, shouldPause: true, throttleReason: .batteryLow)
            }
        }

        let thermalOnly = thermalDecision(thermalState: thermalState, baseCap: cappedBase)
        if thermalOnly.shouldPause { return thermalOnly }

        if isOnACPower {
            return thermalOnly
        }

        return SemanticWorkerCapDecision(
            maxWorkers: min(1, thermalOnly.maxWorkers),
            shouldPause: false,
            throttleReason: thermalOnly.throttleReason
        )
    }

    private static func thermalDecision(
        thermalState: ProcessInfo.ThermalState,
        baseCap: Int
    ) -> SemanticWorkerCapDecision {
        switch thermalState {
        case .nominal:
            return SemanticWorkerCapDecision(maxWorkers: baseCap, shouldPause: false, throttleReason: nil)
        case .fair:
            return SemanticWorkerCapDecision(maxWorkers: min(2, baseCap), shouldPause: false, throttleReason: .thermalFair)
        case .serious:
            return SemanticWorkerCapDecision(maxWorkers: 1, shouldPause: false, throttleReason: .thermalSerious)
        case .critical:
            return SemanticWorkerCapDecision(maxWorkers: 0, shouldPause: true, throttleReason: .thermalCritical)
        @unknown default:
            return SemanticWorkerCapDecision(maxWorkers: 1, shouldPause: false, throttleReason: .thermalSerious)
        }
    }
}