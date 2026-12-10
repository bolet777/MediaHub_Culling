import Foundation

/// ETA basée sur une fenêtre glissante de commits `valid` (slice 044 D-06).
public actor SemanticThroughputTracker {
    public static let windowSeconds: TimeInterval = 60
    public static let minimumRateForETA: Double = 0.1

    private var validatedTimestamps: [Date] = []

    public init() {}

    public func recordValidCommit(at date: Date = Date()) {
        validatedTimestamps.append(date)
        prune(reference: date)
    }

    public func reset() {
        validatedTimestamps.removeAll()
    }

    public func effectiveRate(reference: Date = Date()) -> Double {
        prune(reference: reference)
        guard !validatedTimestamps.isEmpty else { return 0 }
        return Double(validatedTimestamps.count) / Self.windowSeconds
    }

    public func estimatedRemainingSeconds(pending: Int, reference: Date = Date()) -> TimeInterval? {
        guard pending > 0 else { return 0 }
        let rate = effectiveRate(reference: reference)
        guard rate >= Self.minimumRateForETA else { return nil }
        return TimeInterval(pending) / rate
    }

    private func prune(reference: Date) {
        let cutoff = reference.addingTimeInterval(-Self.windowSeconds)
        validatedTimestamps.removeAll { $0 < cutoff }
    }
}