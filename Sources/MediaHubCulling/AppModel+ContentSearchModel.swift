import CullingCore
import CullingMedia
import Foundation

extension AppModel {
    func testingSetSemanticModelStore(_ store: SemanticModelStore) {
        semanticModel.setStore(store)
    }

    func configureSemanticModelStoreIfNeeded(applicationSupport: URL) {
        guard semanticModel.semanticModelStore == nil else { return }
        let directory = SemanticModelStore.defaultSemanticModelDirectory(beneath: applicationSupport)
        semanticModel.setStore(SemanticModelStore(semanticModelDirectory: directory))
    }

    /// Relu au lancement et après import ou retrait.
    func reconcileContentSearchModelAfterFailedImport() {
        guard let store = semanticModel.semanticModelStore else {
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
        guard let store = semanticModel.semanticModelStore else {
            applyContentSearchModelAvailability(.absent)
            return
        }
        let applicationSupport = store.semanticModelDirectory.deletingLastPathComponent()
        do {
            let outcome = try SemanticModelLaunch.refresh(
                store: store,
                applicationSupport: applicationSupport,
                developmentRoot: semanticModel.testingIgnoreDevelopmentSemanticRoot
                    ? nil
                    : SemanticModelBundleLocator.bundleRootFromEnvironment(),
                embeddedRootOverride: semanticModel.testingEmbeddedSemanticRoot,
                trustInjectedEmbeddedRoot: semanticModel.testingTrustInjectedEmbeddedRoot
            )
            applySemanticModelLaunchOutcome(outcome)
        } catch {
            semanticServices = .productionUnconfigured()
            semanticModel.setSource(.none)
            semanticModel.setMigrationNotice(nil)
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
        let store = semanticModel.semanticModelStore
        let applicationSupport = store?.semanticModelDirectory.deletingLastPathComponent()
        let developmentRoot: URL? = semanticModel.testingIgnoreDevelopmentSemanticRoot
            ? nil
            : SemanticModelBundleLocator.bundleRootFromEnvironment()
        let embeddedRoot = semanticModel.testingEmbeddedSemanticRoot
        let trust = semanticModel.testingTrustInjectedEmbeddedRoot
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
        if !semanticModel.testingIgnoreDevelopmentSemanticRoot,
           SemanticModelBundleLocator.bundleRootFromEnvironment() != nil
        {
            return false
        }
        guard let store = semanticModel.semanticModelStore else { return false }
        if (try? store.activeUserReplacementPackage()) != nil { return false }
        let embedded = semanticModel.testingEmbeddedSemanticRoot ?? SemanticModelBundleLocator.embeddedBundleRootURL()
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
            semanticModel.setSource(.none)
            semanticModel.setMigrationNotice(nil)
            applyContentSearchModelAvailability(.absent)
            reinstallRefusedContentSearchController()
        case let .ready(root, source, migration):
            semanticModel.setMigrationNotice(migration)
            applyReadySemanticPackage(root: root, source: source)
        case let .damaged(notice):
            semanticServices = .productionUnconfigured()
            semanticModel.setSource(.none)
            semanticModel.setMigrationNotice(nil)
            applyContentSearchModelAvailability(.invalid(notice: notice))
            reinstallRefusedContentSearchController()
        case .reimportRequired:
            semanticServices = .productionUnconfigured()
            semanticModel.setSource(.none)
            semanticModel.setMigrationNotice(.reimportRequired)
            applyContentSearchModelAvailability(.invalid(notice: .reimportRequired))
            reinstallRefusedContentSearchController()
        }
    }

    func applyContentSearchModelAvailability(_ availability: ContentSearchModelAvailability) {
        semanticModel.setAvailability(availability)
        switch availability {
        case .ready:
            applySemanticModelReadiness(.ready)
        case .absent, .verifying:
            applySemanticModelReadiness(.unconfigured)
        case let .invalid(notice):
            applySemanticModelReadiness(.unavailable(message: ContentSearchL10n.semanticNotice(notice)))
        case .importing:
            break
        }
        contentSearchBlockingPanelDismissed = false
        refreshContentSearchPanelPresentation()
        semanticAutoStartNoteModelReadinessChanged()
    }

    func beginSemanticModelImport() {
        semanticModel.setMaintenanceFailure(nil)
        guard semanticModel.semanticModelImportScope == nil else { return }
        semanticModel.setImportFailure(nil)
        guard let folder = chooseSemanticModelFolder() else { return }
        runSemanticModelImport(from: folder)
    }

    func requestSemanticModelReplacement() {
        semanticModel.requestReplacement()
    }

    func confirmSemanticModelReplacement() {
        semanticModel.closeReplacement()
        beginSemanticModelImport()
    }

    func cancelSemanticModelReplacement() {
        semanticModel.closeReplacement()
    }

    func requestSemanticModelRestore() {
        semanticModel.requestRestore()
    }

    func confirmSemanticModelRestore() {
        semanticModel.closeRestore()
        // Slice 093 : un import en cours pourrait reposer le remplacement juste après.
        guard semanticModel.semanticModelImportScope == nil else { return }
        performSemanticModelRestore()
    }

    func cancelSemanticModelRestore() {
        semanticModel.closeRestore()
    }

    func requestRedundantImportRemoval() {
        semanticModel.requestRedundantImportRemoval()
    }

    func confirmRedundantImportRemoval() {
        semanticModel.closeRedundantImportRemoval()
        guard semanticModel.semanticModelImportScope == nil else { return }
        performRedundantImportRemoval()
    }

    func cancelRedundantImportRemoval() {
        semanticModel.closeRedundantImportRemoval()
    }

    /// Slice 093 : l'annulation est demandée, mais la place reste prise jusqu'à la fin de la tâche.
    /// Un nouvel import ne peut pas écrire dans le dossier du modèle en même temps que celui-ci.
    func cancelSemanticModelImport() {
        semanticModel.cancelImport()
    }

    func dismissContentSearchImportFailure() {
        semanticModel.setImportFailure(nil)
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
        semanticModel.setMaintenanceFailure(nil)
        releaseContentSearchModelResources()
        do {
            try semanticModel.semanticModelStore?.clearUserReplacementMarker()
            try semanticModel.semanticModelStore?.removeActivePackage()
        } catch {
            semanticModel.setMaintenanceFailure(ContentSearchText.Settings.restoreFailed)
        }
        refreshContentSearchModelAvailability()
    }

    /// Retire seulement la copie importée ignorée par le runtime. L'index des photos n'est pas touché.
    private func performRedundantImportRemoval() {
        guard semanticModel.contentSearchModelSource == .embedded else { return }
        semanticModel.setMaintenanceFailure(nil)
        do {
            try semanticModel.semanticModelStore?.clearUserReplacementMarker()
            try semanticModel.semanticModelStore?.removeActivePackage()
        } catch {
            semanticModel.setMaintenanceFailure(ContentSearchText.Settings.removeCopyFailed)
        }
        semanticModel.setMigrationNotice(nil)
        refreshContentSearchPanelPresentation()
    }

    private func runSemanticModelImport(from source: URL) {
        guard let store = semanticModel.semanticModelStore else { return }
        let cancelFlag = SemanticModelImportCancelFlag()
        let scope = WorkScope()
        semanticModel.startImport(scope: scope, cancelFlag: cancelFlag)
        applyContentSearchModelAvailability(.importing(step: ContentSearchL10n.importStep(.verifying)))
        semanticModel.setImportProgress(nil)

        let runner = semanticModel.semanticModelImportRunner
        scope.launch(priority: .userInitiated) { [weak self] in
            let result = await runner.run(source, store, { cancelFlag.isCancelled() }, { [weak self] step in
                Task { @MainActor in
                    guard let model = self, model.semanticModel.isCurrentImport(scope) else { return }
                    model.applyContentSearchModelAvailability(.importing(step: ContentSearchL10n.importStep(step)))
                }
            })
            await MainActor.run { [weak self] in
                // Slice 093 : seul l'import courant libère sa place et publie son résultat.
                guard let model = self, model.semanticModel.endImport(scope) else { return }
                model.finishSemanticModelImport(result, cancelled: cancelFlag.isCancelled())
            }
        }
    }

    /// Un succès est appliqué même après une annulation : le paquet est déjà en place sur le disque.
    /// Après une annulation, un refus n'affiche pas de message.
    private func finishSemanticModelImport(
        _ result: Result<SemanticModelStoredPackage, SemanticModelImportRefusal>, cancelled: Bool
    ) {
        switch result {
        case .success(let package):
            do {
                try finishSemanticModelReplacement(package)
            } catch {
                semanticModel.setImportFailure(ContentSearchText.importRefusalMessage(.manifestInvalid("")))
                reconcileContentSearchModelAfterFailedImport()
            }
        case .failure(let refusal):
            if refusal != .cancelled, !cancelled {
                semanticModel.setImportFailure(ContentSearchText.importRefusalMessage(refusal))
            }
            reconcileContentSearchModelAfterFailedImport()
        }
    }

    /// Import réussi : pose le marqueur de remplacement, sans toucher à l'index des photos.
    func finishSemanticModelReplacement(_ package: SemanticModelStoredPackage) throws {
        try semanticModel.semanticModelStore?.markUserReplacementActive(packageID: package.packageID)
        semanticModel.setImportFailure(nil)
        semanticModel.setMigrationNotice(nil)
        applyReadySemanticPackage(root: package.rootURL, source: .userReplacement)
    }

    func applyReadySemanticPackage(root: URL, source: SemanticModelActiveSource) {
        semanticServices = semanticIndexingServicesWithPolicy(.configured(bundleRoot: root))
        semanticModel.setSource(source)
        applyContentSearchModelAvailability(.ready)
        if semanticModel.testingTrustInjectedEmbeddedRoot { return }
        let damagedNotice: SemanticModelNotice = source == .embedded ? .embeddedDamaged : .replacementDamaged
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
                applyContentSearchModelAvailability(.invalid(notice: damagedNotice))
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
}