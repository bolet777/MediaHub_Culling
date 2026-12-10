import Foundation
import IOKit.ps

public struct SystemConditionSnapshot: Equatable, Sendable {
    public var thermalState: ProcessInfo.ThermalState
    public var isOnACPower: Bool
    public var batteryLevelPercent: Int?
    public var isLowPowerModeEnabled: Bool

    public init(
        thermalState: ProcessInfo.ThermalState,
        isOnACPower: Bool,
        batteryLevelPercent: Int?,
        isLowPowerModeEnabled: Bool
    ) {
        self.thermalState = thermalState
        self.isOnACPower = isOnACPower
        self.batteryLevelPercent = batteryLevelPercent
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
    }
}

/// Observateurs thermique / alimentation (production ou injectés).
public final class SystemConditionMonitoring: @unchecked Sendable {
    public let thermal: ThermalStateProviding
    public let power: PowerStateProviding

    public init(
        thermal: ThermalStateProviding = LiveThermalStateProvider(),
        power: PowerStateProviding = LivePowerStateProvider()
    ) {
        self.thermal = thermal
        self.power = power
    }

    public func snapshot() -> SystemConditionSnapshot {
        SystemConditionSnapshot(
            thermalState: thermal.thermalState,
            isOnACPower: power.isOnACPower,
            batteryLevelPercent: power.batteryLevelPercent,
            isLowPowerModeEnabled: power.isLowPowerModeEnabled
        )
    }
}

public actor SemanticIndexingWorkerCapGate {
    public static let shared = SemanticIndexingWorkerCapGate()

    private var allowedWorkers: Int
    private var rampTask: Task<Void, Never>?

    public init(initialAllowed: Int = SemanticEncodingConcurrency.productionWorkerCount()) {
        allowedWorkers = max(0, initialAllowed)
    }

    public func allowedWorkerCount() -> Int { allowedWorkers }

    public func testing_reset(to value: Int = SemanticEncodingConcurrency.productionWorkerCount()) {
        rampTask?.cancel()
        rampTask = nil
        allowedWorkers = max(0, value)
    }

    /// Baisse immédiate ; hausse progressive (un worker toutes les 0,5 s).
    public func applyTarget(_ target: Int) {
        let clamped = max(0, target)
        if clamped <= allowedWorkers {
            rampTask?.cancel()
            rampTask = nil
            allowedWorkers = clamped
            return
        }
        rampTask?.cancel()
        rampTask = Task {
            while !Task.isCancelled {
                let current = allowedWorkers
                if current >= clamped { break }
                allowedWorkers = current + 1
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    /// Un worker d’indice `workerIndex` attend tant qu’il dépasse le plafond courant.
    public func waitUntilActive(workerIndex: Int, isCancelled: @Sendable () -> Bool) async {
        while workerIndex >= allowedWorkers && !isCancelled() {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}

public struct LivePowerStateProvider: PowerStateProviding, Sendable {
    public init() {}

    public var isOnACPower: Bool {
        MacPowerSourceSnapshot.current()?.isOnACPower ?? true
    }

    public var batteryLevelPercent: Int? {
        MacPowerSourceSnapshot.current()?.batteryLevelPercent
    }

    public var isLowPowerModeEnabled: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }
}

private struct MacPowerSourceSnapshot {
    var isOnACPower: Bool
    var batteryLevelPercent: Int?

    static func current() -> MacPowerSourceSnapshot? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any]
            else { continue }
            guard (desc[kIOPSTransportTypeKey] as? Int) == 3 else { continue }
            let onAC = (desc[kIOPSPowerSourceStateKey] as? String) == "AC Power"
            let percent: Int?
            if let current = desc[kIOPSCurrentCapacityKey] as? Int {
                percent = current
            } else {
                percent = nil
            }
            return MacPowerSourceSnapshot(isOnACPower: onAC, batteryLevelPercent: percent)
        }
        return MacPowerSourceSnapshot(isOnACPower: true, batteryLevelPercent: nil)
    }
}