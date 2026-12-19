import CullingCore
import CullingMedia
import Foundation

extension AppModel {
    func beginContentSearchLibraryAnalysis() {
        guard case .ready = semanticModel.contentSearchModelAvailability else {
            publishContentSearchAnalysisStartBlocked(ContentSearchText.Analysis.modelUnavailable)
            return
        }
        guard selectedLibrary?.state == .online else {
            publishContentSearchAnalysisStartBlocked(ContentSearchText.Analysis.libraryOffline)
            return
        }
        startSemanticIndexing()
    }

    func publishContentSearchAnalysisStartBlocked(_ message: String) {
        guard !message.isEmpty else { return }
        contentSearchState.setAnalysisStartBlocked(message)
        refreshContentSearchPanelPresentation()
    }

    func cancelContentSearchLibraryAnalysis() {
        cancelSemanticIndexing(keepingModelReadiness: true)
    }

    func refreshContentSearchFromCorpus() {
        contentSearchState.contentSearchRanking.corpusCache.clear()
        installContentSearchController()
        guard let controller = contentSearchController, controller.isActive else { return }
        controller.refreshFromCorpusUpdate(readiness: contentSearchReadiness, libraryOnline: contentSearchLibraryOnline)
    }

    func contentSearchCaptureFrozenCorpusToken() {
        contentSearchState.captureFrozenCorpusToken { [weak self] in
            guard let self else { return nil }
            return try await self.currentContentSearchCorpusToken()
        }
    }

    func contentSearchClearFrozenCorpusToken() {
        contentSearchState.clearFrozenCorpusToken()
    }

    func contentSearchObserveCorpusChange(current: SemanticIndex.CorpusInvalidationToken) {
        guard let controller = contentSearchController, controller.isActive else { return }
        guard case .result = controller.state else { return }
        guard let frozen = contentSearchState.contentSearchFrozenCorpusToken else { return }
        guard current != frozen else { return }
        let delta = max(0, current.validCount - frozen.validCount)
        controller.setNewlyAnalyzedSinceQuery(delta)
    }

    func contentSearchCorpusIsStaleForFrozenResult() -> Bool {
        guard let frozen = contentSearchState.contentSearchFrozenCorpusToken,
              let current = contentSearchState.contentSearchRanking.latestCorpusToken
        else { return false }
        return current != frozen
    }

    /// Lecture synchrone du jeton — réservée aux captures « Actualiser » / validation, hors pas d’analyse.
    func currentContentSearchCorpusToken() async throws -> SemanticIndex.CorpusInvalidationToken? {
        guard let catalog, let libraryID = selectedLibraryID else { return nil }
        let space = semanticServices.configuration.activeVectorSpace
        let token = try await ContentSearchCorpusCache.readInvalidationToken(
            catalog: catalog, libraryID: libraryID, space: space
        )
        contentSearchState.contentSearchRanking.recordCorpusToken(token)
        return token
    }

    func contentSearchNoteCorpusAfterIndexingProgress() {
        guard contentSearchController?.isActive == true,
              case .result = contentSearch
        else { return }
        guard contentSearchState.corpusPollDue(at: CFAbsoluteTimeGetCurrent()) else { return }
        guard let catalog, let libraryID = selectedLibraryID else { return }
        let space = semanticServices.configuration.activeVectorSpace
        let catalogForWorker = catalog
        contentSearchState.keepCorpusPoll(Task { @MainActor [weak self] in
            guard let self else { return }
            let token = try? await ContentSearchCorpusCache.readInvalidationToken(
                catalog: catalogForWorker, libraryID: libraryID, space: space
            )
            guard !Task.isCancelled, let token else { return }
            self.contentSearchState.contentSearchRanking.recordCorpusToken(token)
            self.contentSearchObserveCorpusChange(current: token)
        })
    }

    func contentSearchClearCorpusRuntimeState() {
        contentSearchState.clearCorpusRuntimeState()
    }
}