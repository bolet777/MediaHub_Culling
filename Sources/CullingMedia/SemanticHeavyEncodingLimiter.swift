import Foundation

/// Un seul encodage Core ML lourd à la fois (hors MainActor). Annulation coopérative en attente.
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

    private var occupied = false
    private var waiters: [Waiter] = []

    /// Essai : invoqué lorsqu'un encodeur est mis en file d'attente du slot.
    public var testingWaiterEnqueued: (@Sendable () -> Void)?

    public func acquire() async -> Slot {
        if Task.isCancelled { return .cancelled }
        if !occupied {
            occupied = true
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
        if waiters.isEmpty {
            occupied = false
            return
        }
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

    /// Essais uniquement : vide le slot et annule les attentes (évite les fuites entre tests).
    public func testing_reset() {
        occupied = false
        let pending = waiters
        waiters = []
        for waiter in pending {
            waiter.continuation.resume(returning: .cancelled)
        }
    }
}