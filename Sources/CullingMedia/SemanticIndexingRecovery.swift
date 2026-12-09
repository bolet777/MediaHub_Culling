import CullingCore
import Foundation

/// Reprise explicite des encodages abandonnés (hors run actif).
public enum SemanticIndexingRecovery {
    /// Remet à `pending` les `inProgress` dont la session n'est pas active au moment de l'écriture DB.
    public static func recoverAbandonedInProgress(
        index: SemanticIndex,
        vectorSpaceID: String,
        preservingSessionIDs: Set<UUID>? = nil
    ) throws -> Int {
        if let preservingSessionIDs {
            return try index.recoverAbandonedInProgress(
                vectorSpaceID: vectorSpaceID,
                preservingSessionIDs: preservingSessionIDs
            )
        }
        return try SemanticEncodingSessionRegistry.shared.withActiveSessions { live in
            try index.recoverAbandonedInProgress(
                vectorSpaceID: vectorSpaceID,
                preservingSessionIDs: live
            )
        }
    }
}