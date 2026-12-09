import CullingCore
import CullingMedia
import Foundation

/// Matrice FP16 résidente par (catalogue, bibliothèque, espace, jeton). Construite hors MainActor.
@MainActor
final class ContentSearchCorpusCache {
    struct Key: Equatable, Sendable {
        var catalogInstanceID: UUID
        var libraryID: Int64
        var vectorSpaceID: String
        var token: SemanticIndex.CorpusInvalidationToken
    }

    private(set) var residentCorpus: SemanticSearchCorpus?
    private(set) var residentKey: Key?

    /// Compteur d’appels réels à `SemanticSearchCorpus.build` (injectable pour les tests).
    var testingCorpusBuildCount = 0

    func clear() {
        residentCorpus = nil
        residentKey = nil
    }

    func key(
        catalogInstanceID: UUID,
        libraryID: Int64,
        vectorSpaceID: String,
        token: SemanticIndex.CorpusInvalidationToken
    ) -> Key {
        Key(
            catalogInstanceID: catalogInstanceID,
            libraryID: libraryID,
            vectorSpaceID: vectorSpaceID,
            token: token
        )
    }

    func corpusIfMatching(_ key: Key) -> SemanticSearchCorpus? {
        guard residentKey == key, let residentCorpus else { return nil }
        return residentCorpus
    }

    /// Construit ou renvoie le corpus en cache pour ce jeton.
    func corpus(
        catalog: Catalog,
        libraryID: Int64,
        space: SemanticVectorSpace,
        token: SemanticIndex.CorpusInvalidationToken,
        catalogInstanceID: UUID
    ) async throws -> SemanticSearchCorpus {
        let key = key(
            catalogInstanceID: catalogInstanceID,
            libraryID: libraryID,
            vectorSpaceID: space.id,
            token: token
        )
        if let hit = corpusIfMatching(key) { return hit }

        let catalogForWorker = catalog
        let built = try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let index = try SemanticIndex.openOrCreate(catalog: catalogForWorker, activeVectorSpace: space)
            defer { try? index.shutDown() }
            return try SemanticSearchCorpus.build(
                index: index,
                catalogInstanceID: catalogInstanceID,
                libraryID: libraryID,
                vectorSpace: space
            )
        }.value

        testingCorpusBuildCount += 1
        residentCorpus = built
        residentKey = key
        return built
    }

    /// Lecture du jeton hors MainActor (n’ouvre pas l’index sur le fil d’interface).
    static func readInvalidationToken(
        catalog: Catalog,
        libraryID: Int64,
        space: SemanticVectorSpace
    ) async throws -> SemanticIndex.CorpusInvalidationToken? {
        let catalogForWorker = catalog
        return try await Task.detached(priority: .utility) {
            let index = try SemanticIndex.openOrCreate(catalog: catalogForWorker, activeVectorSpace: space)
            defer { try? index.shutDown() }
            return try index.corpusInvalidationToken(libraryID: libraryID, vectorSpaceID: space.id)
        }.value
    }
}