import CullingMedia
import Foundation

public final class FakeThermalStateProvider: ThermalStateProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var state: ProcessInfo.ThermalState

    public init(thermalState: ProcessInfo.ThermalState = .nominal) {
        self.state = thermalState
    }

    public var thermalState: ProcessInfo.ThermalState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    public func setThermalState(_ value: ProcessInfo.ThermalState) {
        lock.lock()
        state = value
        lock.unlock()
    }
}

public final class FakePowerStateProvider: PowerStateProviding, @unchecked Sendable {
    private let lock = NSLock()
    public var isOnACPower: Bool
    public var batteryLevelPercent: Int?
    public var isLowPowerModeEnabled: Bool

    public init(
        isOnACPower: Bool = true,
        batteryLevelPercent: Int? = 80,
        isLowPowerModeEnabled: Bool = false
    ) {
        self.isOnACPower = isOnACPower
        self.batteryLevelPercent = batteryLevelPercent
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
    }

    public func setOnACPower(_ value: Bool) {
        lock.lock()
        isOnACPower = value
        lock.unlock()
    }

    public func setBatteryLevelPercent(_ value: Int?) {
        lock.lock()
        batteryLevelPercent = value
        lock.unlock()
    }

    public func setLowPowerModeEnabled(_ value: Bool) {
        lock.lock()
        isLowPowerModeEnabled = value
        lock.unlock()
    }
}

public final class FakeAutoStartClock: AutoStartClock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    private var sleepContinuations: [CheckedContinuation<Void, Never>] = []

    public init(startingAt date: Date = Date(timeIntervalSinceReferenceDate: 0)) {
        current = date
    }

    public func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    public func advance(by seconds: TimeInterval) {
        lock.lock()
        current = current.addingTimeInterval(seconds)
        let pending = sleepContinuations
        sleepContinuations = []
        lock.unlock()
        for continuation in pending {
            continuation.resume()
        }
    }

    public func sleep(until date: Date) async throws {
        if date <= now() { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            if date <= current {
                lock.unlock()
                continuation.resume()
                return
            }
            sleepContinuations.append(continuation)
            lock.unlock()
        }
        lock.lock()
        if date > current {
            current = date
        }
        lock.unlock()
    }
}