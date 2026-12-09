import Foundation

/// Encodages Core ML lourds concurrents (hors MainActor). Annulation coopérative en attente.
public actor SemanticHeavyEncodingLimiter {
    public static let shared = SemanticHeavyEncodingLimiter()

    public enum Slot: Sendable, Equatable {
        case acquired
        case cancelled
    }

    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Slot, Never>
    }

    private var inUse = 0
    private var maxSlots = SemanticEncodingConcurrency.productionWorkerCount()
    private var waiters: [Waiter] = []

    /// Essai : invoqué lorsqu'un encodeur est mis en file d'attente du slot.
    public var testingWaiterEnqueued: (@Sendable () -> Void)?

    public func acquire() async -> Slot {
        if Task.isCancelled { return .cancelled }
        if inUse < maxSlots {
            inUse += 1
            return .acquired
        }
        let waiterID = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Slot, Never>) in
                waiters.append(Waiter(id: waiterID, continuation: continuation))
                testingWaiterEnqueued?()
            }
        } onCancel: {
            Task { await self.cancelWaiter(waiterID) }
        }
    }

    public func release() {
        if inUse > 0 { inUse -= 1 }
        if waiters.isEmpty { return }
        if inUse >= maxSlots { return }
        inUse += 1
        let next = waiters.removeFirst()
        next.continuation.resume(returning: .acquired)
    }

    private func cancelWaiter(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = waiters.remove(at: index)
        waiter.continuation.resume(returning: .cancelled)
    }

    public func testing_setWaiterEnqueued(_ hook: (@Sendable () -> Void)?) {
        testingWaiterEnqueued = hook
    }

    public func testing_setMaxSlots(_ value: Int) {
        maxSlots = max(1, value)
    }

    public func testing_inUseCount() -> Int { inUse }

    /// Essais uniquement : vide les slots et annule les attentes (évite les fuites entre tests).
    public func testing_reset() {
        inUse = 0
        maxSlots = SemanticEncodingConcurrency.productionWorkerCount()
        let pending = waiters
        waiters = []
        for waiter in pending {
            waiter.continuation.resume(returning: .cancelled)
        }
    }
}