import CullingCore
import CullingMedia
import Foundation

extension AppModel {
    func testingSetSemanticModelStore(_ store: SemanticModelStore) {
        semanticModelStore = store
    }

    func configureSemanticModelStoreIfNeeded(applicationSupport: URL) {
        guard semanticModelStore == nil else { return }
        let directory = SemanticModelStore.defaultSemanticModelDirectory(beneath: applicationSupport)
        semanticModelStore = SemanticModelStore(semanticModelDirectory: directory)
    }

    /// Relu au lancement et après import ou retrait.
    func reconcileContentSearchModelAfterFailedImport() {
        guard let store = semanticModelStore else {
            applyContentSearchModelAvailability(.absent)
            return
        }
        if (try? store.activePackage()) != nil, semanticServices.configuration.bundleRootURL != nil {
            applyContentSearchModelAvailability(.ready)
        } else {
            refreshContentSearchModelAvailability()
        }
    }

    func refreshContentSearchModelAvailability() {
        guard let store = semanticModelStore else {
            applyContentSearchModelAvailability(.absent)
            return
        }
        do {
            switch try SemanticModelLaunch.refresh(store: store) {
            case .noPackage:
                semanticServices = .productionUnconfigured()
                applyContentSearchModelAvailability(.absent)
                reinstallRefusedContentSearchController()
            case let .ready(root):
                applyReadySemanticPackage(root: root)
            case let .damaged(message):
                semanticServices = .productionUnconfigured()
                applyContentSearchModelAvailability(.invalid(message: message))
                applySemanticModelReadiness(.unavailable(message: message))
                reinstallRefusedContentSearchController()
            case let .reimportRequired(message):
                semanticServices = .productionUnconfigured()
                applyContentSearchModelAvailability(.invalid(message: message))
                applySemanticModelReadiness(.unavailable(message: message))
                reinstallRefusedContentSearchController()
            }
        } catch {
            semanticServices = .productionUnconfigured()
            applyContentSearchModelAvailability(.absent)
            applySemanticModelReadiness(.unconfigured)
        }
    }

    func applyContentSearchModelAvailability(_ availability: ContentSearchModelAvailability) {
        contentSearchModelAvailability = availability
        switch availability {
        case .ready:
            applySemanticModelReadiness(.ready)
        case .absent:
            applySemanticModelReadiness(.unconfigured)
        case let .invalid(message):
            applySemanticModelReadiness(.unavailable(message: message))
        case .importing:
            break
        }
        contentSearchBlockingPanelDismissed = false
        refreshContentSearchPanelPresentation()
    }

    func beginSemanticModelImport() {
        guard semanticModelImportScope == nil else { return }
        contentSearchImportFailure = nil
        guard let folder = chooseSemanticModelFolder() else { return }
        runSemanticModelImport(from: folder)
    }

    func cancelSemanticModelImport() {
        semanticModelImportCancelFlag?.cancel()
        semanticModelImportScope?.cancelAll()
        semanticModelImportScope = nil
        if case .importing = contentSearchModelAvailability {
            refreshContentSearchModelAvailability()
        }
    }

    func dismissContentSearchImportFailure() {
        contentSearchImportFailure = nil
        refreshContentSearchPanelPresentation()
    }

    func dismissContentSearchBlockingPanel() {
        contentSearchBlockingPanelDismissed = true
        refreshContentSearchPanelPresentation()
    }

    func requestSemanticModelRemoval() {
        pendingSemanticModelRemoval = true
    }

    func confirmSemanticModelRemoval() {
        pendingSemanticModelRemoval = false
        guard chooseSemanticModelRemovalConfirmation() else { return }
        performSemanticModelRemoval()
    }

    func cancelSemanticModelRemoval() {
        pendingSemanticModelRemoval = false
    }

    private func performSemanticModelRemoval() {
        cancelSemanticModelImport()
        if let idle = contentSearchTextEncoder as? IdleUnloadingTextEncoder {
            idle.releaseResources()
        } else if let core = contentSearchTextEncoder as? CoreMLSemanticTextEncoder {
            core.releaseResources()
        }
        contentSearchTextEncoder = nil
        contentSearchQueryTokenizer = nil
        contentSearchController?.removeActiveSearch()
        do {
            try semanticModelStore?.removeActivePackage()
        } catch {}
        semanticServices = .productionUnconfigured()
        applyContentSearchModelAvailability(.absent)
        reinstallRefusedContentSearchController()
    }

    private func runSemanticModelImport(from source: URL) {
        guard let store = semanticModelStore else { return }
        let cancelFlag = SemanticModelImportCancelFlag()
        semanticModelImportCancelFlag = cancelFlag
        let scope = WorkScope()
        semanticModelImportScope = scope
        applyContentSearchModelAvailability(.importing(step: ContentSearchText.Import.verify))
        semanticModelImportProgress = nil

        let storeRef = store
        scope.launch(priority: .userInitiated) { [weak self] in
            let paired = SemanticVectorSpace.msiglipImageFP16V2
            let result: Result<SemanticModelStoredPackage, SemanticModelImportRefusal>
            do {
                let textBundle = try SemanticTextBundle.load(from: source, pairedImageSpace: paired)
                let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
                let coreEncoder = try CoreMLSemanticTextEncoder(bundle: textBundle)
                result = await storeRef.importPackage(
                    from: source,
                    textEncoder: coreEncoder,
                    tokenize: { text in
                        try tokenizer.encode(text).ids
                    },
                    isCancelled: { cancelFlag.isCancelled() },
                    onStep: { step in
                        Task { @MainActor [weak self] in
                            self?.applyContentSearchModelAvailability(.importing(step: step))
                        }
                    }
                )
            } catch let error as SemanticTextBundleError {
                if case .legacyImageRecipe = error {
                    result = .failure(.legacyImageRecipe)
                } else {
                    result = .failure(.modelLoadFailed)
                }
            } catch {
                result = .failure(.modelLoadFailed)
            }
            await MainActor.run {
                guard let self else { return }
                self.semanticModelImportScope = nil
                self.semanticModelImportCancelFlag = nil
                switch result {
                case .success(let package):
                    self.contentSearchImportFailure = nil
                    self.applyReadySemanticPackage(root: package.rootURL)
                case .failure(let refusal):
                    if refusal == .cancelled {
                        self.reconcileContentSearchModelAfterFailedImport()
                    } else {
                        self.contentSearchImportFailure = ContentSearchText.importRefusalMessage(refusal)
                        self.reconcileContentSearchModelAfterFailedImport()
                    }
                }
            }
        }
    }

    func applyReadySemanticPackage(root: URL) {
        semanticServices = SemanticIndexingServices.configured(bundleRoot: root)
        applyContentSearchModelAvailability(.ready)
        Task { @MainActor in
            do {
                let textBundle = try SemanticTextBundle.load(from: root, pairedImageSpace: .msiglipImageFP16V2)
                let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
                self.contentSearchQueryTokenizer = PackageContentQueryTokenizer(tokenizer: tokenizer)
                let encoder = try ContentSearchProduction.makeTextEncoder(bundleRoot: root)
                self.contentSearchTextEncoder = encoder
                self.reinstallProductionContentSearchController(
                    packageRoot: root,
                    textEncoder: encoder,
                    tokenizer: PackageContentQueryTokenizer(tokenizer: tokenizer)
                )
            } catch {
                applyContentSearchModelAvailability(.invalid(message: SemanticModelLaunch.damagedUserMessage))
                reinstallRefusedContentSearchController()
            }
        }
    }

    func reinstallRefusedContentSearchController() {
        let space = semanticServices.configuration.activeVectorSpace
        let controller = ContentSearchController(
            dependencies: ContentSearchController.Dependencies(
                tokenizer: RefusedContentQueryTokenizer(),
                textEncoder: MockSemanticTextEncoder(dimension: space.dimension),
                vectorSpace: space,
                prepareTextEncoder: {},
                rank: { [weak self] input in
                    guard let self else { throw CancellationError() }
                    return try await Task { @MainActor in
                        try await self.rankContentSearch(input: input)
                    }.value
                }
            )
        )
        wireContentSearchController(controller)
    }

    private func reinstallProductionContentSearchController(
        packageRoot: URL,
        textEncoder: SemanticTextEncoding,
        tokenizer: ContentQueryTokenizing
    ) {
        let deps = ContentSearchProduction.makeDependencies(
            model: self,
            packageRoot: packageRoot,
            textEncoder: textEncoder,
            tokenizer: tokenizer
        )
        let controller = ContentSearchController(dependencies: deps)
        wireContentSearchController(controller)
    }

    /// Recalcule le panneau d’état (index sémantique, vue courante) sans bloquer le rendu de l’en-tête.
    func refreshContentSearchPanelPresentation() {
        guard filterSearchMode == .content else {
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
        guard contentSearchModelAvailability == .ready else { return false }
        if isContentSearchActive { return false }
        if case .preparing = contentSearch { return false }
        if case .searching = contentSearch { return false }
        if contentSearchImportFailure?.isEmpty == false { return false }
        if selectedLibrary?.state != .online, !contentSearchLibraryHasAnyValidEmbedding { return false }
        if contentSearchCorpusExceedsLimit, !contentSearchBlockingPanelDismissed { return false }
        if semanticIndexingStatus.phase.isRunning, !contentSearchLibraryHasAnyValidEmbedding { return false }
        return contentSearchLibraryHasAnyValidEmbedding
    }

    private func computeContentSearchPanelPresentation(
        checkViewEligibility: Bool
    ) -> ContentSearchPanelPresentation? {
        guard filterSearchMode == .content else { return nil }
        if isContentSearchActive { return nil }
        if case .preparing = contentSearch { return nil }
        if case .searching = contentSearch { return nil }
        if let message = contentSearchImportFailure, !message.isEmpty {
            return .importFailed(message)
        }
        switch contentSearchModelAvailability {
        case .absent:
            return .noModel
        case let .importing(step):
            return .importing(step: step, progress: semanticModelImportProgress)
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

    private var contentSearchLibraryHasAnyValidEmbedding: Bool {
        guard let catalog, let libraryID = selectedLibraryID else { return false }
        return (try? contentSearchValidEmbeddingCount(catalog: catalog, libraryID: libraryID)) ?? 0 > 0
    }

    private var contentSearchCurrentViewHasEligibleEmbedding: Bool {
        guard contentSearchLibraryHasAnyValidEmbedding else { return false }
        guard let catalog, let libraryID = selectedLibraryID else { return false }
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
}

private extension SemanticIndexingStatus.Phase {
    var isRunning: Bool {
        if case .running = self { return true }
        return false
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