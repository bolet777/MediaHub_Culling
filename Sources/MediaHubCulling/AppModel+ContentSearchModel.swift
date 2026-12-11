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
        let applicationSupport = store.semanticModelDirectory.deletingLastPathComponent()
        do {
            let outcome = try SemanticModelLaunch.refresh(
                store: store,
                applicationSupport: applicationSupport,
                developmentRoot: testingIgnoreDevelopmentSemanticRoot
                    ? nil
                    : SemanticModelBundleLocator.bundleRootFromEnvironment(),
                embeddedRootOverride: testingEmbeddedSemanticRoot,
                trustInjectedEmbeddedRoot: testingTrustInjectedEmbeddedRoot
            )
            applySemanticModelLaunchOutcome(outcome)
        } catch {
            semanticServices = .productionUnconfigured()
            contentSearchModelSource = .none
            contentSearchMigrationNotice = nil
            applyContentSearchModelAvailability(.absent)
            applySemanticModelReadiness(.unconfigured)
        }
    }

    /// Première passe d'intégrité : l'état « vérification » est publié avant le contrôle, puis le résultat.
    func resolveContentSearchModelForLaunch() async {
        if contentSearchModelNeedsFullEmbeddedVerification() {
            applyContentSearchModelAvailability(.verifying)
            await Task.yield()
        }
        let store = semanticModelStore
        let applicationSupport = store?.semanticModelDirectory.deletingLastPathComponent()
        let developmentRoot: URL? = testingIgnoreDevelopmentSemanticRoot
            ? nil
            : SemanticModelBundleLocator.bundleRootFromEnvironment()
        let embeddedRoot = testingEmbeddedSemanticRoot
        let trust = testingTrustInjectedEmbeddedRoot
        let outcome: SemanticModelLaunchOutcome
        do {
            outcome = try await Task.detached(priority: .userInitiated) {
                guard let store, let applicationSupport else { return .noPackage }
                return try SemanticModelLaunch.refresh(
                    store: store,
                    applicationSupport: applicationSupport,
                    developmentRoot: developmentRoot,
                    embeddedRootOverride: embeddedRoot,
                    trustInjectedEmbeddedRoot: trust
                )
            }.value
        } catch {
            outcome = .noPackage
        }
        applySemanticModelLaunchOutcome(outcome)
    }

    func contentSearchModelNeedsFullEmbeddedVerification() -> Bool {
        guard !semanticServices.configuration.activeVectorSpace.isSimulated else { return false }
        if !testingIgnoreDevelopmentSemanticRoot,
           SemanticModelBundleLocator.bundleRootFromEnvironment() != nil
        {
            return false
        }
        guard let store = semanticModelStore else { return false }
        if (try? store.activeUserReplacementPackage()) != nil { return false }
        let embedded = testingEmbeddedSemanticRoot ?? SemanticModelBundleLocator.embeddedBundleRootURL()
        guard let embedded else { return false }
        let support = store.semanticModelDirectory.deletingLastPathComponent()
        return EmbeddedSemanticPackageGuard.needsFullEmbeddedVerification(
            at: embedded,
            applicationSupport: support,
            appBuildReference: CullingBuildReference.from(bundle: .main)
        )
    }

    private func applySemanticModelLaunchOutcome(_ outcome: SemanticModelLaunchOutcome) {
        switch outcome {
        case .noPackage:
            semanticServices = .productionUnconfigured()
            contentSearchModelSource = .none
            contentSearchMigrationNotice = nil
            applyContentSearchModelAvailability(.absent)
            reinstallRefusedContentSearchController()
        case let .ready(root, source, migration):
            contentSearchMigrationNotice = migration
            applyReadySemanticPackage(root: root, source: source)
        case let .damaged(message):
            semanticServices = .productionUnconfigured()
            contentSearchModelSource = .none
            contentSearchMigrationNotice = nil
            applyContentSearchModelAvailability(.invalid(message: message))
            applySemanticModelReadiness(.unavailable(message: message))
            reinstallRefusedContentSearchController()
        case let .reimportRequired(message):
            semanticServices = .productionUnconfigured()
            contentSearchModelSource = .none
            contentSearchMigrationNotice = .reimportRequired
            applyContentSearchModelAvailability(.invalid(message: message))
            applySemanticModelReadiness(.unavailable(message: message))
            reinstallRefusedContentSearchController()
        }
    }

    func applyContentSearchModelAvailability(_ availability: ContentSearchModelAvailability) {
        contentSearchAvailabilityTrace.append(availability)
        contentSearchModelAvailability = availability
        switch availability {
        case .ready:
            applySemanticModelReadiness(.ready)
        case .absent, .verifying:
            applySemanticModelReadiness(.unconfigured)
        case let .invalid(message):
            applySemanticModelReadiness(.unavailable(message: message))
        case .importing:
            break
        }
        contentSearchBlockingPanelDismissed = false
        refreshContentSearchPanelPresentation()
        semanticAutoStartNoteModelReadinessChanged()
    }

    func beginSemanticModelImport() {
        guard semanticModelImportScope == nil else { return }
        contentSearchImportFailure = nil
        guard let folder = chooseSemanticModelFolder() else { return }
        runSemanticModelImport(from: folder)
    }

    func requestSemanticModelReplacement() {
        guard semanticModelImportScope == nil else { return }
        pendingSemanticModelReplacement = true
    }

    func confirmSemanticModelReplacement() {
        pendingSemanticModelReplacement = false
        beginSemanticModelImport()
    }

    func cancelSemanticModelReplacement() {
        pendingSemanticModelReplacement = false
    }

    func requestSemanticModelRestore() {
        pendingSemanticModelRestore = true
    }

    func confirmSemanticModelRestore() {
        pendingSemanticModelRestore = false
        performSemanticModelRestore()
    }

    func cancelSemanticModelRestore() {
        pendingSemanticModelRestore = false
    }

    func requestRedundantImportRemoval() {
        pendingRedundantImportRemoval = true
    }

    func confirmRedundantImportRemoval() {
        pendingRedundantImportRemoval = false
        performRedundantImportRemoval()
    }

    func cancelRedundantImportRemoval() {
        pendingRedundantImportRemoval = false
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

    private func releaseContentSearchModelResources() {
        cancelSemanticModelImport()
        if let idle = contentSearchTextEncoder as? IdleUnloadingTextEncoder {
            idle.releaseResources()
        } else if let core = contentSearchTextEncoder as? CoreMLSemanticTextEncoder {
            core.releaseResources()
        }
        contentSearchTextEncoder = nil
        contentSearchQueryTokenizer = nil
        contentSearchController?.removeActiveSearch()
    }

    /// Retire le remplacement et repasse sur le modèle embarqué. L'index des photos n'est pas touché.
    private func performSemanticModelRestore() {
        releaseContentSearchModelResources()
        do {
            try semanticModelStore?.clearUserReplacementMarker()
            try semanticModelStore?.removeActivePackage()
        } catch {}
        refreshContentSearchModelAvailability()
    }

    /// Retire seulement la copie importée ignorée par le runtime. L'index des photos n'est pas touché.
    private func performRedundantImportRemoval() {
        guard contentSearchModelSource == .embedded else { return }
        do {
            try semanticModelStore?.clearUserReplacementMarker()
            try semanticModelStore?.removeActivePackage()
        } catch {}
        contentSearchMigrationNotice = nil
        refreshContentSearchPanelPresentation()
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
                    onStep: { [weak self] step in
                        Task { @MainActor in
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
            await MainActor.run { [weak self] in
                guard let model = self else { return }
                model.semanticModelImportScope = nil
                model.semanticModelImportCancelFlag = nil
                switch result {
                case .success(let package):
                    do {
                        try model.finishSemanticModelReplacement(package)
                    } catch {
                        model.contentSearchImportFailure = ContentSearchText.importRefusalMessage(.manifestInvalid(""))
                        model.reconcileContentSearchModelAfterFailedImport()
                    }
                case .failure(let refusal):
                    if refusal == .cancelled {
                        model.reconcileContentSearchModelAfterFailedImport()
                    } else {
                        model.contentSearchImportFailure = ContentSearchText.importRefusalMessage(refusal)
                        model.reconcileContentSearchModelAfterFailedImport()
                    }
                }
            }
        }
    }

    /// Import réussi : pose le marqueur de remplacement, sans toucher à l'index des photos.
    func finishSemanticModelReplacement(_ package: SemanticModelStoredPackage) throws {
        try semanticModelStore?.markUserReplacementActive(packageID: package.packageID)
        contentSearchImportFailure = nil
        contentSearchMigrationNotice = nil
        applyReadySemanticPackage(root: package.rootURL, source: .userReplacement)
    }

    func applyReadySemanticPackage(root: URL, source: SemanticModelActiveSource) {
        semanticServices = semanticIndexingServicesWithPolicy(.configured(bundleRoot: root))
        contentSearchModelSource = source
        applyContentSearchModelAvailability(.ready)
        if testingTrustInjectedEmbeddedRoot { return }
        let damagedMessage = source == .embedded
            ? EmbeddedSemanticPackageGuard.embeddedDamagedUserMessage
            : SemanticModelLaunch.damagedUserMessage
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
                applyContentSearchModelAvailability(.invalid(message: damagedMessage))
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
        case .verifying:
            return .verifying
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
        if contentSearchDiscoveryRunning, semanticRunToken != nil {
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
        if case .running = discovery { return true }
        return false
    }

    private var contentSearchDiscoveryPhotosFound: Int {
        if case let .running(found) = discovery { return max(found, photos.count) }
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
        contentSearchMigrationNotice == .redundantImport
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