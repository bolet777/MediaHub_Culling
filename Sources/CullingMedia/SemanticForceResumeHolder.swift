import Foundation

/// Drapeau thread-safe « Reprendre quand même » (slice 044).
public final class SemanticForceResumeHolder: @unchecked Sendable {
    public static let shared = SemanticForceResumeHolder()
    private let lock = NSLock()
    private var value = false

    private init() {}

    public func get() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    public func set(_ newValue: Bool) {
        lock.lock()
        value = newValue
        lock.unlock()
    }
}