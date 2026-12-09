import Foundation

/// Contexte de lecture « servi » : espace vectoriel actif et bibliothèques encore listées.
public struct SemanticEmbeddingServeContext: Sendable, Equatable {
    public var activeVectorSpaceID: String
    public var visibleLibraryIDs: Set<Int64>

    public init(activeVectorSpaceID: String, visibleLibraryIDs: Set<Int64>) {
        self.activeVectorSpaceID = activeVectorSpaceID
        self.visibleLibraryIDs = visibleLibraryIDs
    }
}