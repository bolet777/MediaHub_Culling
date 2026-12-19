import Combine
import CullingCore
import CullingMedia
import Foundation

/// Chantier C9 : état du modèle sémantique (disponibilité, source, avis de migration, import et maintenance,
/// confirmations en attente) et magasin du modèle. La logique (lancement, vérification, import, restauration,
/// retrait, contrôleurs) reste dans `AppModel+ContentSearchModel.swift`, qui coordonne les éléments d'`AppModel`.
@MainActor
final class SemanticModelManager: ObservableObject {
    @Published private(set) var contentSearchModelAvailability: ContentSearchModelAvailability = .absent
    @Published private(set) var contentSearchModelSource: SemanticModelActiveSource = .none
    @Published private(set) var contentSearchMigrationNotice: EmbeddedSemanticMigration.Notice?
    @Published private(set) var semanticModelImportProgress: Double?
    @Published private(set) var contentSearchImportFailure: String?
    /// Slice 093 : restauration ou retrait de copie du modèle qui n'a pas abouti. Effacé à l'action suivante.
    @Published private(set) var semanticModelMaintenanceFailure: String?
    @Published private(set) var pendingSemanticModelReplacement = false
    @Published private(set) var pendingSemanticModelRestore = false
    @Published private(set) var pendingRedundantImportRemoval = false
    /// Racine embarquée injectée par les tests. Le chemin réel lit le bundle.
    var testingEmbeddedSemanticRoot: URL?
    /// Accepte une racine de test sans l'empreinte du modèle de production.
    var testingTrustInjectedEmbeddedRoot = false
    /// Ignore `MEDIAHUB_SEMANTIC_MODEL_ROOT` le temps d'un test.
    var testingIgnoreDevelopmentSemanticRoot = false
    /// Disponibilités publiées, dans l'ordre ; les tests la vident avant un scénario.
    var contentSearchAvailabilityTrace: [ContentSearchModelAvailability] = []
    private(set) var semanticModelStore: SemanticModelStore?
    private(set) var semanticModelImportScope: WorkScope?
    private var semanticModelImportCancelFlag: SemanticModelImportCancelFlag?
    /// Travail d'import injectable (slice 093).
    var semanticModelImportRunner = SemanticModelImportRunner.production

    func setStore(_ store: SemanticModelStore) {
        semanticModelStore = store
    }

    func setAvailability(_ availability: ContentSearchModelAvailability) {
        contentSearchAvailabilityTrace.append(availability)
        contentSearchModelAvailability = availability
    }

    func setSource(_ source: SemanticModelActiveSource) {
        contentSearchModelSource = source
    }

    func setMigrationNotice(_ notice: EmbeddedSemanticMigration.Notice?) {
        contentSearchMigrationNotice = notice
    }

    func setImportProgress(_ progress: Double?) {
        semanticModelImportProgress = progress
    }

    func setImportFailure(_ text: String?) {
        contentSearchImportFailure = text
    }

    func setMaintenanceFailure(_ text: String?) {
        semanticModelMaintenanceFailure = text
    }

    /// Refusée pendant un import : il occupe déjà le dossier du modèle.
    func requestReplacement() {
        guard semanticModelImportScope == nil else { return }
        pendingSemanticModelReplacement = true
    }

    func closeReplacement() {
        pendingSemanticModelReplacement = false
    }

    func requestRestore() {
        pendingSemanticModelRestore = true
    }

    func closeRestore() {
        pendingSemanticModelRestore = false
    }

    func requestRedundantImportRemoval() {
        pendingRedundantImportRemoval = true
    }

    func closeRedundantImportRemoval() {
        pendingRedundantImportRemoval = false
    }

    /// Prend la place de l'import : un seul à la fois.
    func startImport(scope: WorkScope, cancelFlag: SemanticModelImportCancelFlag) {
        semanticModelImportCancelFlag = cancelFlag
        semanticModelImportScope = scope
    }

    func isCurrentImport(_ scope: WorkScope) -> Bool {
        semanticModelImportScope === scope
    }

    /// Seul l'import courant libère sa place.
    func endImport(_ scope: WorkScope) -> Bool {
        guard semanticModelImportScope === scope else { return false }
        semanticModelImportScope = nil
        semanticModelImportCancelFlag = nil
        return true
    }

    /// Slice 093 : l'annulation est demandée, mais la place reste prise jusqu'à la fin de la tâche.
    func cancelImport() {
        semanticModelImportCancelFlag?.cancel()
        semanticModelImportScope?.cancelAll()
    }
}
