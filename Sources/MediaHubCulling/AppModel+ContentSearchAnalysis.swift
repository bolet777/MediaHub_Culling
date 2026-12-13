import CullingCore
import CullingMedia
import Foundation

extension AppModel {
    func beginContentSearchLibraryAnalysis() {
        guard case .ready = contentSearchModelAvailability else {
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
        contentSearchAnalysisStartBlockedMessage = message
        refreshContentSearchPanelPresentation()
    }

    func cancelContentSearchLibraryAnalysis() {
        cancelSemanticIndexing(keepingModelReadiness: true)
    }

    func refreshContentSearchFromCorpus() {
        contentSearchCorpusCache.clear()
        installContentSearchController()
        guard let controller = contentSearchController, controller.isActive else { return }
        let readiness: SemanticModelReadiness = {
            if semanticServices.configuration.activeVectorSpace.isSimulated { return .ready }
            switch contentSearchModelAvailability {
            case .ready: return .ready
            case .absent, .verifying: return .unconfigured
            case let .invalid(notice): return .unavailable(message: ContentSearchL10n.semanticNotice(notice))
            case .importing: return semanticModelReadiness
            }
        }()
        let online = selectedLibrary?.state == .online
        controller.refreshFromCorpusUpdate(readiness: readiness, libraryOnline: online)
    }

    func contentSearchCaptureFrozenCorpusToken() {
        contentSearchFrozenTokenCaptureGeneration &+= 1
        let generation = contentSearchFrozenTokenCaptureGeneration
        Task { @MainActor [weak self] in
            guard let self, generation == self.contentSearchFrozenTokenCaptureGeneration else { return }
            if let token = try? await self.currentContentSearchCorpusToken() {
                guard generation == self.contentSearchFrozenTokenCaptureGeneration else { return }
                self.contentSearchFrozenCorpusToken = token
            }
        }
    }

    func contentSearchClearFrozenCorpusToken() {
        contentSearchFrozenTokenCaptureGeneration &+= 1
        contentSearchFrozenCorpusToken = nil
    }

    func contentSearchObserveCorpusChange(current: SemanticIndex.CorpusInvalidationToken) {
        guard let controller = contentSearchController, controller.isActive else { return }
        guard case .result = controller.state else { return }
        guard let frozen = contentSearchFrozenCorpusToken else { return }
        guard current != frozen else { return }
        let delta = max(0, current.validCount - frozen.validCount)
        controller.setNewlyAnalyzedSinceQuery(delta)
    }

    func contentSearchCorpusIsStaleForFrozenResult() -> Bool {
        guard let frozen = contentSearchFrozenCorpusToken,
              let current = contentSearchLatestCorpusToken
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
        contentSearchLatestCorpusToken = token
        return token
    }

    func contentSearchNoteCorpusAfterIndexingProgress() {
        guard contentSearchController?.isActive == true,
              case .result = contentSearch
        else { return }
        let now = CFAbsoluteTimeGetCurrent()
        let minInterval = 1.0
        if now - contentSearchLastCorpusTokenPoll < minInterval { return }
        contentSearchLastCorpusTokenPoll = now
        contentSearchCorpusTokenPollTask?.cancel()
        guard let catalog, let libraryID = selectedLibraryID else { return }
        let space = semanticServices.configuration.activeVectorSpace
        let catalogForWorker = catalog
        contentSearchCorpusTokenPollTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let token = try? await ContentSearchCorpusCache.readInvalidationToken(
                catalog: catalogForWorker, libraryID: libraryID, space: space
            )
            guard !Task.isCancelled, let token else { return }
            self.contentSearchLatestCorpusToken = token
            self.contentSearchObserveCorpusChange(current: token)
        }
    }

    func contentSearchClearCorpusRuntimeState() {
        contentSearchCorpusCache.clear()
        contentSearchLatestCorpusToken = nil
        contentSearchCorpusTokenPollTask?.cancel()
        contentSearchCorpusTokenPollTask = nil
        contentSearchLastCorpusTokenPoll = 0
        contentSearchRankedEntryIDs = nil
    }
}