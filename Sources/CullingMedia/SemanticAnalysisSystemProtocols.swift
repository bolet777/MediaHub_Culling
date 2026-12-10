import Foundation

public protocol ThermalStateProviding: Sendable {
    var thermalState: ProcessInfo.ThermalState { get }
}

public protocol PowerStateProviding: Sendable {
    var isOnACPower: Bool { get }
    /// `nil` sur poste sans batterie.
    var batteryLevelPercent: Int? { get }
    var isLowPowerModeEnabled: Bool { get }
}

/// Horloge injectable pour le délai de démarrage automatique.
public protocol AutoStartClock: Sendable {
    func now() -> Date
    /// Attend jusqu’à `date` (annulable via tâche).
    func sleep(until date: Date) async throws
}

public struct LiveThermalStateProvider: ThermalStateProviding, Sendable {
    public init() {}
    public var thermalState: ProcessInfo.ThermalState {
        ProcessInfo.processInfo.thermalState
    }
}

public struct LiveAutoStartClock: AutoStartClock, Sendable {
    public init() {}
    public func now() -> Date { Date() }
    public func sleep(until date: Date) async throws {
        let interval = date.timeIntervalSinceNow
        if interval > 0 {
            try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
    }
}