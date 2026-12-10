import Foundation

/// Priorité légère : l'indexation sémantique cède à la découverte et aux mots-clés signalés par l'app.
public actor BackgroundWorkAdmission {
    public static let shared = BackgroundWorkAdmission()

    private var discoveryDepth = 0
    private var keywordDepth = 0

    public func discoveryBegan() {
        discoveryDepth += 1
    }

    public func discoveryEnded() {
        discoveryDepth = max(0, discoveryDepth - 1)
    }

    public func keywordBegan() {
        keywordDepth += 1
    }

    public func keywordEnded() {
        keywordDepth = max(0, keywordDepth - 1)
    }

    /// Attend que découverte / mots-clés en cours se terminent (annulation coopérative).
    public func waitForHigherPriorityWork(isCancelled: @Sendable () -> Bool) async {
        while (discoveryDepth > 0 || keywordDepth > 0) && !isCancelled() {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    public func testing_reset() {
        discoveryDepth = 0
        keywordDepth = 0
    }

    public func hasHigherPriorityWork() -> Bool {
        discoveryDepth > 0 || keywordDepth > 0
    }
}