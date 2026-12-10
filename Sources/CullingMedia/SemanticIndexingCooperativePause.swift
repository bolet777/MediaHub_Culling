import Foundation

/// Signal de pause coopérative (fin de l’image en cours, sans annulation brutale des tâches).
public actor SemanticIndexingCooperativePause {
    public static let shared = SemanticIndexingCooperativePause()

    private var pauseHandler: (() async -> Void)?

    public func register(pauseHandler: @escaping () async -> Void) {
        self.pauseHandler = pauseHandler
    }

    public func unregister() {
        pauseHandler = nil
    }

    public func requestPause() async {
        await pauseHandler?()
    }

    public func testing_reset() {
        pauseHandler = nil
    }
}