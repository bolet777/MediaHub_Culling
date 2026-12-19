import CullingMedia
import Foundation

extension AppModel {
    var contentSearchAnalysisPresentation: ContentSearchAnalysisPresentation? {
        _ = semanticSession.autoStartCountdownTick
        _ = semanticSession.throughputETA
        return ContentSearchAnalysisPresentation.make(from: contentSearchAnalysisPresentationInput())
    }

    func contentSearchAnalysisPresentationInput() -> ContentSearchAnalysisPresentation.Input {
        ContentSearchAnalysisPresentation.Input(
            contentSearchActive: isContentSearchActive,
            modelReady: isSemanticModelReadyForContentAnalysisPresentation(),
            libraryOnline: selectedLibrary?.state == .online,
            userPaused: loadSemanticAnalysisPolicy().userPaused,
            autoAnalyzeEnabled: loadSemanticAnalysisPolicy().autoAnalyzeEnabled,
            autoStartSecondsRemaining: semanticAutoStartCountdownSeconds(),
            indexingPhase: semanticIndexingStatus.phase,
            systemPauseReason: semanticSession.systemPauseReason,
            systemThrottleReason: semanticSession.systemThrottleReason,
            progressSnapshot: semanticSession.progressSnapshot,
            remainingInView: contentSearchRemainingWithoutVectorInView,
            eta: semanticSession.throughputETA
        )
    }

    var contentSearchRemainingWithoutVectorInView: Int? {
        guard let coverage = contentSearchController?.lastCoverage, coverage.entriesInView > 0 else { return nil }
        return max(0, coverage.entriesInView - coverage.eligible)
    }

    /// Indicateur discret hors mode Contenu pendant l'analyse ([spec 044 FR-007 / BQ-044-1]).
    var librarySemanticAnalysisGlobalIndicator: LibrarySemanticAnalysisGlobalIndicator? {
        guard !isContentSearchActive else { return nil }
        guard selectedLibrary?.state == .online else { return nil }
        guard isSemanticModelReadyForContentAnalysisPresentation() else { return nil }
        if loadSemanticAnalysisPolicy().userPaused { return nil }

        let progress: (done: Int, total: Int)?
        switch semanticIndexingStatus.phase {
        case let .running(done, total), let .encoding(_, done, total):
            progress = total > 0 ? (done, total) : nil
        case .idle:
            if semanticSession.systemPauseReason != nil || semanticSession.systemThrottleReason != nil,
               let snap = semanticSession.progressSnapshot,
               snap.total > 0
            {
                progress = (snap.done, snap.total)
            } else {
                progress = nil
            }
        }
        guard let progress else { return nil }

        let running: Bool
        switch semanticIndexingStatus.phase {
        case .running, .encoding: running = true
        case .idle: running = false
        }
        guard running || semanticSession.systemPauseReason != nil || semanticSession.systemThrottleReason != nil else { return nil }

        let percent = min(100, max(0, Int((Double(progress.done) / Double(progress.total) * 100).rounded())))
        let showsPause: Bool = {
            switch semanticIndexingStatus.phase {
            case .running, .encoding: return true
            case .idle: return false
            }
        }()
        return LibrarySemanticAnalysisGlobalIndicator(
            label: ContentSearchText.Analysis.libraryWideProgress(percent: percent),
            accessibility: ContentSearchText.Analysis.libraryWideProgressAccessibility(percent: percent),
            detailLine: nil,
            showsPauseButton: showsPause,
            showsResumeDespiteSystemButton: semanticSession.systemPauseReason != nil
        )
    }

    private func isSemanticModelReadyForContentAnalysisPresentation() -> Bool {
        if semanticServices.configuration.activeVectorSpace.isSimulated { return true }
        if case .ready = semanticModel.contentSearchModelAvailability { return true }
        if case .ready = semanticModelReadiness { return true }
        return false
    }
}

struct LibrarySemanticAnalysisGlobalIndicator: Equatable {
    var label: String
    var accessibility: String
    var detailLine: String?
    var showsPauseButton: Bool
    var showsResumeDespiteSystemButton: Bool
}