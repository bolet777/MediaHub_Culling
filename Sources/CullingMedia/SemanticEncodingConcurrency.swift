import Foundation

/// Bornes de parallélisme d'encodage image en production (slice 043, M3).
public enum SemanticEncodingConcurrency {
    /// Défaut : 4 — rendement utile jusqu'à ~57 photos/s sur M3 ; 8 n'ajoute que ~13 %.
    public static let defaultWorkerCount = 4

    /// Nombre de workers pour une passe d'indexation (1…cœurs performants, plafond `defaultWorkerCount`).
    public static func productionWorkerCount() -> Int {
        let performance = ProcessInfo.processInfo.activeProcessorCount
        return min(defaultWorkerCount, max(1, performance))
    }
}