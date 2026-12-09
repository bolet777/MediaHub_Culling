import CullingCore
import Foundation

/// Effacement sémantique coordonné (sessions d'encodage + identité fichier + handles).
public enum SemanticIndexErasure {
    public static func erase(
        catalog: Catalog, closing index: SemanticIndex
    ) throws -> SemanticIndexEraseOutcome {
        installCoordinationIfNeeded()
        return try SemanticIndex.erase(for: catalog, closing: index)
    }

    /// Branche le registre des sessions (idempotent).
    public static func installCoordinationIfNeeded() {
        _ = semanticIndexCoordinationWire
    }
}

private let semanticIndexCoordinationWire: Void = {
    SemanticIndexLiveCoordination.activeEncodingSessions = {
        SemanticEncodingSessionRegistry.shared.snapshot()
    }
    SemanticIndexLiveCoordination.activeEncodingSessionsForDatabasePath = { path in
        SemanticEncodingSessionRegistry.shared.activeSessions(onDatabasePath: path)
    }
}()

extension SemanticIndexer {
    static func wireSemanticIndexCoordinationIfNeeded() {
        SemanticIndexErasure.installCoordinationIfNeeded()
    }
}