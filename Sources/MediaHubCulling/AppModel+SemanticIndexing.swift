import CullingCore
import CullingMedia
import Foundation

struct SemanticServedReadResult: Sendable {
  var vector: Data
  var sourceBinding: SemanticSourceBinding
}

extension AppModel {
  // Lectures et opérations d'index. Le run d'analyse, ses tâches et son état sont dans `SemanticSearchSession`
  // (slice 067).

  func eraseSemanticIndex() async throws -> SemanticIndexEraseOutcome {
    guard let catalog else { throw SemanticIndexError.closed }
    cancelSemanticIndexing(keepingModelReadiness: true)
    return try await Task.detached(priority: .userInitiated) {
      try SemanticIndex.erase(for: catalog, closing: nil)
    }.value
  }

  func resumeSemanticIndexingAfterAppActivation() {
    guard let catalog else { return }
    let vectorSpace = semanticServices.configuration.activeVectorSpace
    Task.detached(priority: .utility) {
      guard let index = try? SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: vectorSpace) else {
        return
      }
      defer { try? index.shutDown() }
      _ = try? SemanticIndexingRecovery.recoverAbandonedInProgress(
        index: index,
        vectorSpaceID: vectorSpace.id
      )
    }
  }

  /// Contexte de lecture sûre : bibliothèques encore listées et espace actif configuré.
  func semanticEmbeddingServeContext() -> SemanticEmbeddingServeContext? {
    guard catalog != nil else { return nil }
    let visible = Set(libraryList.libraries.filter { !$0.hidden }.map(\.id))
    return SemanticEmbeddingServeContext(
      activeVectorSpaceID: semanticServices.configuration.activeVectorSpace.id,
      visibleLibraryIDs: visible
    )
  }

  /// Lecture servie (`nil` si photo absente, bibliothèque masquée, vecteur invalide, etc.).
  func servedSemanticEmbedding(assetID: Int64) async throws -> Data? {
    try await servedSemanticEmbeddingRecord(assetID: assetID)?.vector
  }

  /// Même lecture sûre, avec la liaison de source nécessaire pour figer une référence.
  func servedSemanticEmbeddingRecord(assetID: Int64) async throws -> SemanticServedReadResult? {
    guard let catalog else { return nil }
    let catalogForRead = catalog
    let expectedCatalogInstanceID = try catalogForRead.catalogInstanceID()
    let activeSpace = semanticServices.configuration.activeVectorSpace
    let expectedSpaceID = activeSpace.id

    let read: SemanticServedReadResult? = try await Task.detached(priority: .userInitiated) {
      guard let photo = try catalogForRead.photo(id: assetID), photo.state == .present else { return nil }
      let workerContext = SemanticEmbeddingServeContext(
        activeVectorSpaceID: activeSpace.id,
        visibleLibraryIDs: [photo.libraryId]
      )
      let index = try SemanticIndex.openOrCreate(catalog: catalogForRead, activeVectorSpace: activeSpace)
      defer { try? index.shutDown() }
      guard let record = try index.servedEmbeddingRecord(
        assetID: assetID, context: workerContext, photoInCatalog: photo
      ) else { return nil }
      return SemanticServedReadResult(vector: record.vector, sourceBinding: record.sourceBinding)
    }.value

    guard let read else { return nil }
    guard let currentCatalog = self.catalog,
          currentCatalog === catalogForRead,
          try currentCatalog.catalogInstanceID() == expectedCatalogInstanceID
    else { return nil }
    guard let context = semanticEmbeddingServeContext() else { return nil }
    guard context.activeVectorSpaceID == expectedSpaceID else { return nil }
    guard let photo = try currentCatalog.photo(id: assetID), photo.state == .present else { return nil }
    guard context.visibleLibraryIDs.contains(photo.libraryId) else { return nil }
    guard read.sourceBinding.matches(photo: photo) else { return nil }
    return read
  }

  /// Bascule d'espace actif : enregistre le nouvel espace et invalide les `valid` de l'ancien.
  func applySemanticVectorSpaceChange(previousSpaceID: String) async throws {
    guard let catalog else { return }
    let active = semanticServices.configuration.activeVectorSpace
    guard previousSpaceID != active.id else { return }
    cancelSemanticIndexing(keepingModelReadiness: true)
    try await Task.detached(priority: .userInitiated) {
      let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: active)
      defer { try? index.shutDown() }
      try index.register(vectorSpace: active)
      _ = try index.markAllStale(vectorSpaceID: previousSpaceID)
    }.value
  }
}