import CullingCore
import CullingMedia
import Foundation

extension AppModel {
    /// Recalcule le panneau d’état (index sémantique, vue courante) sans bloquer le rendu de l’en-tête.
    func refreshContentSearchPanelPresentation() {
        guard filterBar.filterSearchMode == .content else {
            contentSearchPanelRefreshGeneration += 1
            if contentSearchPanelPresentation != nil { contentSearchPanelPresentation = nil }
            return
        }
        if let immediate = computeContentSearchPanelPresentation(checkViewEligibility: false) {
            contentSearchPanelRefreshGeneration += 1
            contentSearchPanelPresentation = immediate
            return
        }
        guard contentSearchPanelNeedsViewEligibilityCheck else {
            contentSearchPanelRefreshGeneration += 1
            contentSearchPanelPresentation = nil
            return
        }
        contentSearchPanelPresentation = nil
        contentSearchPanelRefreshGeneration += 1
        let generation = contentSearchPanelRefreshGeneration
        Task { @MainActor in
            await Task.yield()
            guard generation == contentSearchPanelRefreshGeneration else { return }
            contentSearchPanelPresentation = computeContentSearchPanelPresentation(checkViewEligibility: true)
        }
    }

    private var contentSearchPanelNeedsViewEligibilityCheck: Bool {
        guard semanticModel.contentSearchModelAvailability == .ready else { return false }
        if isContentSearchActive { return false }
        if case .preparing = contentSearch { return false }
        if case .searching = contentSearch { return false }
        if semanticModel.contentSearchImportFailure?.isEmpty == false { return false }
        if selectedLibrary?.state != .online, !contentSearchLibraryHasAnyValidEmbedding { return false }
        if contentSearchCorpusExceedsLimit, !contentSearchBlockingPanelDismissed { return false }
        if semanticIndexingStatus.phase.isRunning, !contentSearchLibraryHasAnyValidEmbedding { return false }
        return contentSearchLibraryHasAnyValidEmbedding
    }

    private func computeContentSearchPanelPresentation(
        checkViewEligibility: Bool
    ) -> ContentSearchPanelPresentation? {
        guard filterBar.filterSearchMode == .content else { return nil }
        if isContentSearchActive { return nil }
        if case .preparing = contentSearch { return nil }
        if case .searching = contentSearch { return nil }
        if let message = semanticModel.contentSearchImportFailure, !message.isEmpty {
            return .importFailed(message)
        }
        switch semanticModel.contentSearchModelAvailability {
        case .absent:
            return .noModel
        case .verifying:
            return .verifying
        case let .importing(step):
            return .importing(step: step, progress: semanticModel.semanticModelImportProgress)
        case .invalid:
            return .damaged
        case .ready:
            break
        }
        if selectedLibrary?.state != .online, !contentSearchLibraryHasAnyValidEmbedding {
            return contentSearchBlockingPanelDismissed ? nil : .offline
        }
        if contentSearchCorpusExceedsLimit {
            return contentSearchBlockingPanelDismissed ? nil : .tooLarge
        }
        if contentSearchDiscoveryRunning, semanticSession.isRunning {
            let found = contentSearchDiscoveryPhotosFound
            return .analysisWaitingForExploration(
                photosFound: ContentSearchText.Panel.explorationPhotosFound(found)
            )
        }
        if semanticIndexingStatus.phase.isRunning && !contentSearchLibraryHasAnyValidEmbedding {
            let done = semanticIndexingStatus.phase.completedCount
            let total = max(semanticIndexingStatus.phase.totalCount, 1)
            return .analysisRunning(
                done: Format.photoCount(done),
                total: Format.photoCount(total)
            )
        }
        if !contentSearchLibraryHasAnyValidEmbedding {
            return .analyzePlaceholder
        }
        if checkViewEligibility, !contentSearchCurrentViewHasEligibleEmbedding {
            return .nothingInView
        }
        return nil
    }

    private var contentSearchDiscoveryRunning: Bool {
        if case .running = libraryRun.discovery { return true }
        return false
    }

    private var contentSearchDiscoveryPhotosFound: Int {
        if case let .running(found) = libraryRun.discovery { return max(found, photos.count) }
        return photos.count
    }

    private var contentSearchLibraryHasAnyValidEmbedding: Bool {
        guard let catalog, let libraryID = selectedLibraryID else { return false }
        return (try? contentSearchValidEmbeddingCount(catalog: catalog, libraryID: libraryID)) ?? 0 > 0
    }

    private var contentSearchCurrentViewHasEligibleEmbedding: Bool {
        guard contentSearchLibraryHasAnyValidEmbedding else { return false }
        guard let catalog, selectedLibraryID != nil else { return false }
        let entries = (try? buildBrowseSnapshotForContentSearch().entries) ?? []
        guard !entries.isEmpty else { return false }
        let space = semanticServices.configuration.activeVectorSpace
        guard let index = try? SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space) else { return false }
        defer { try? index.shutDown() }
        guard let context = semanticEmbeddingServeContext() else { return false }
        let photosByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        for entry in entries {
            guard let photo = photosByID[entry.identity], photo.state == .present else { continue }
            if (try? index.servedEmbeddingRecord(assetID: photo.id, context: context, photoInCatalog: photo)) != nil {
                return true
            }
        }
        return false
    }

    private var contentSearchCorpusExceedsLimit: Bool {
        guard let catalog, let libraryID = selectedLibraryID else { return false }
        let count = (try? contentSearchValidEmbeddingCount(catalog: catalog, libraryID: libraryID)) ?? 0
        return count > SearchCorpusLimit.rows
    }

    var contentSearchLegacyRecipeNotice: String? {
        guard semanticServices.configuration.activeVectorSpace.id == SemanticVectorSpace.msiglipImageFP16V2.id else {
            return nil
        }
        guard let catalog, let libraryID = selectedLibraryID else { return nil }
        let legacy = (try? contentSearchLegacyValidCount(catalog: catalog, libraryID: libraryID)) ?? 0
        guard legacy > 0 else { return nil }
        return ContentSearchText.Legacy.needsReanalysis
    }

    private func contentSearchLegacyValidCount(catalog: Catalog, libraryID: Int64) throws -> Int {
        let active = semanticServices.configuration.activeVectorSpace
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: active)
        defer { try? index.shutDown() }
        return try index.corpusInvalidationToken(
            libraryID: libraryID,
            vectorSpaceID: SemanticVectorSpace.msiglipImageFP16V1.id
        ).validCount
    }

    private func contentSearchValidEmbeddingCount(catalog: Catalog, libraryID: Int64) throws -> Int {
        let space = semanticServices.configuration.activeVectorSpace
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        return try index.corpusInvalidationToken(libraryID: libraryID, vectorSpaceID: space.id).validCount
    }

    /// Indicateur discret sur Réglages tant que la migration 045 signale une copie redondante (047).
    var contentSearchShowsRedundantModelIndicator: Bool {
        semanticModel.contentSearchMigrationNotice == .redundantImport
    }
}

private extension SemanticIndexingStatus.Phase {
    var isRunning: Bool {
        switch self {
        case .running, .encoding: return true
        case .idle: return false
        }
    }

    var completedCount: Int {
        if case let .running(completed, _) = self { return completed }
        return 0
    }

    var totalCount: Int {
        if case let .running(_, total) = self { return total }
        return 0
    }
}