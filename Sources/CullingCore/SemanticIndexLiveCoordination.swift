import Foundation

/// Branchement test / application pour refus d'effacement coordonné (sessions vivantes).
public enum SemanticIndexLiveCoordination {
  /// Par défaut vide ; `CullingMedia` installe le registre des sessions d'encodage.
  public static var activeEncodingSessions: @Sendable () -> Set<UUID> = { [] }

  /// Sessions d'indexation sur un chemin de fichier sémantique précis (prioritaire sur `activeEncodingSessions`).
  public static var activeEncodingSessionsForDatabasePath: @Sendable (String) -> Set<UUID> = { _ in [] }
}