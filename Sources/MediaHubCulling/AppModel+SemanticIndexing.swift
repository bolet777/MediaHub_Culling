import CullingCore
import CullingMedia
import Foundation

struct SemanticServedReadResult: Sendable {
  var vector: Data
  var sourceBinding: SemanticSourceBinding
}

extension AppModel {
  /// Démarre l'indexation pour la bibliothèque indiquée ou la bibliothèque affichée. Aucun démarrage automatique.
    func startSemanticIndexing(libraryID: Int64? = nil, clearingUserPause: Bool = true) {
        testingSemanticIndexingStartCount += 1
        cancelSemanticAutoStartSchedule()
        cancelSemanticSystemAutoResume()
        let policyAtStart = loadSemanticAnalysisPolicy()
        if !clearingUserPause, policyAtStart.userPaused { return }
        if clearingUserPause, policyAtStart.userPaused {
            var policy = policyAtStart
            policy.userPaused = false
            policy.userPausedAt = nil
            saveSemanticAnalysisPolicy(policy)
        }
        semanticSystemPauseReason = nil
        if !semanticForceResumeDespiteSystem {
            SemanticForceResumeHolder.shared.set(false)
        }
        guard fatalError == nil, let catalog, let libraryAccess = access else {
            publishContentSearchAnalysisStartBlocked(ContentSearchText.Analysis.catalogUnavailable)
            return
        }
        guard let targetID = libraryID ?? selectedLibraryID else { return }
        guard libraries.contains(where: { $0.id == targetID }) else { return }
        guard let library = try? catalog.library(id: targetID), library.state == .online else {
            publishContentSearchAnalysisStartBlocked(ContentSearchText.Analysis.libraryOffline)
            return
        }
        contentSearchAnalysisStartBlockedMessage = nil

    if semanticServices.configuration.activeVectorSpace.isSimulated {
      applySemanticModelReadiness(.ready)
    } else {
      applySemanticModelReadiness(semanticModelReadiness)
    }

    cancelSemanticIndexing(keepingModelReadiness: true)
    resetSemanticThroughputTracking()

    let token = UUID()
    semanticRunToken = token
    let runScope = WorkScope()
    semanticScope = runScope
    semanticRunLibraryID = targetID
    applySemanticIndexingStatus(SemanticIndexingStatus(phase: .running(completed: 0, total: 0)))
    refreshContentSearchPanelPresentation()

    let services = semanticIndexingServicesWithPolicy(semanticServices)
    let callbacks = makeSemanticIndexingCallbacks(
      libraryID: targetID,
      token: token,
      scope: runScope
    )
    runScope.launch(priority: .utility) {
      await SemanticIndexingCoordinator.run(
        libraryID: targetID,
        catalog: catalog,
        access: libraryAccess,
        services: services,
        callbacks: callbacks
      )
    }
  }

  func cancelSemanticIndexing(keepingModelReadiness: Bool = false) {
    semanticScope?.cancelAll()
    semanticScope = nil
    semanticRunToken = nil
    semanticRunLibraryID = nil
    pauseSemanticThroughputTracking()
    applySemanticIndexingStatus(SemanticIndexingStatus(phase: .idle))
    if !keepingModelReadiness, semanticServices.configuration.bundleRootURL == nil {
      applySemanticModelReadiness(.unconfigured)
    }
  }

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

  private func makeSemanticIndexingCallbacks(
    libraryID: Int64,
    token: UUID,
    scope: WorkScope
  ) -> SemanticIndexingCoordinator.Callbacks {
    SemanticIndexingCoordinator.Callbacks(
      applyReadiness: { [weak self] readiness in
        await MainActor.run { [weak self] in
          guard let model = self, model.semanticRunToken == token, model.semanticScope === scope else { return }
          model.applySemanticModelReadiness(readiness)
          if case .ready = readiness {} else {
            model.applySemanticIndexingStatus(SemanticIndexingStatus(phase: .idle))
          }
        }
      },
      applyStatus: { [weak self] status in
        await MainActor.run { [weak self] in
          self?.semanticIndexingPublish(status, libraryID: libraryID, token: token, scope: scope)
        }
      },
      applyProgress: { [weak self] done, total in
        await MainActor.run { [weak self] in
          self?.semanticIndexingProgress(done: done, total: total, libraryID: libraryID, token: token, scope: scope)
        }
      },
      applyFinished: { [weak self] outcome in
        await MainActor.run { [weak self] in
          self?.semanticIndexingFinished(libraryID: libraryID, token: token, scope: scope, outcome: outcome)
        }
      },
      applyStartBlocked: { [weak self] message in
        await MainActor.run { [weak self] in
          guard let model = self, model.semanticRunToken == token, model.semanticScope === scope else { return }
          model.publishContentSearchAnalysisStartBlocked(message)
        }
      },
      currentSession: { [weak self] id in
        await MainActor.run { [weak self] in self?.sessions[id] }
      },
      storeSession: { [weak self] session, id in
        await MainActor.run { [weak self] in
          self?.sessions[id]?.stop()
          self?.sessions[id] = session
        }
      }
    )
  }

  private func semanticIndexingPublish(
    _ status: SemanticIndexingStatus,
    libraryID: Int64,
    token: UUID,
    scope: WorkScope
  ) {
    guard semanticIndexingApplies(libraryID: libraryID, token: token, scope: scope) else { return }
    guard libraries.contains(where: { $0.id == libraryID }) else { return }
    applySemanticIndexingStatus(status)
  }

  private func semanticIndexingProgress(
    done: Int,
    total: Int,
    libraryID: Int64,
    token: UUID,
    scope: WorkScope
  ) {
    guard semanticIndexingApplies(libraryID: libraryID, token: token, scope: scope) else { return }
    applySemanticIndexingStatus(SemanticIndexingStatus(phase: .running(completed: done, total: total)))
    noteSemanticThroughputProgress(done: done, total: total)
  }

  private func semanticIndexingFinished(
    libraryID: Int64,
    token: UUID,
    scope: WorkScope,
    outcome: SemanticIndexOutcome
  ) {
    guard semanticIndexingApplies(libraryID: libraryID, token: token, scope: scope) else { return }
    applySemanticIndexingStatus(SemanticIndexingStatus(phase: .idle))
    switch outcome {
    case .cancelled:
      semanticIndexingDidFinishCancelled()
    case .completed:
      semanticSystemPauseReason = nil
      semanticSystemThrottleReason = nil
      semanticCooperativePauseRequestedByUser = false
      scheduleSemanticAutoStartIfNeeded()
    case .indexFailed:
      semanticCooperativePauseRequestedByUser = false
    }
    if semanticRunToken == token {
      semanticScope = nil
      semanticRunToken = nil
      semanticRunLibraryID = nil
    }
  }

  private func semanticIndexingApplies(libraryID: Int64, token: UUID, scope: WorkScope) -> Bool {
    guard libraryID == selectedLibraryID,
          semanticRunToken == token,
          semanticScope === scope,
          libraries.contains(where: { $0.id == libraryID })
    else { return false }
    return true
  }

  func semanticIndexingWillChangeDisplayedLibrary() {
    cancelSemanticAutoStartSchedule()
    cancelSemanticIndexing(keepingModelReadiness: true)
  }

  func semanticIndexingWillWithdrawLibrary(_ libraryID: Int64) {
    if semanticRunLibraryID == libraryID {
      cancelSemanticIndexing(keepingModelReadiness: true)
    }
  }

  /// Contexte de lecture sûre : bibliothèques encore listées et espace actif configuré.
  func semanticEmbeddingServeContext() -> SemanticEmbeddingServeContext? {
    guard catalog != nil else { return nil }
    let visible = Set(libraries.filter { !$0.hidden }.map(\.id))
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