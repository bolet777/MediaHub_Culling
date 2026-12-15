import CullingCore
import CullingMedia
import Foundation

/// Contexte et effets dont la session d'analyse a besoin. Implémenté par `AppModel` ; les tests fournissent un hôte
/// factice. La session ne lit rien d'autre de l'application (slice 067).
@MainActor
protocol SemanticSessionHost: AnyObject {
    var semanticHostCatalog: Catalog? { get }
    var semanticHostAccess: LibraryAccess? { get }
    /// Faux après une erreur fatale du catalogue.
    var semanticHostIsUsable: Bool { get }
    var selectedLibraryID: Int64? { get }
    func semanticHostListsLibrary(_ id: Int64) -> Bool
    var semanticServices: SemanticIndexingServices { get }
    var semanticModelReadiness: SemanticModelReadiness { get }
    var semanticHostModelIsReadyForIndexing: Bool { get }
    func applySemanticModelReadiness(_ readiness: SemanticModelReadiness)
    /// Effets d'affichage d'un état que la session vient d'enregistrer (panneau, corpus, message de démarrage refusé).
    func semanticSessionDidRecord(_ status: SemanticIndexingStatus)
    func publishContentSearchAnalysisStartBlocked(_ message: String)
    func semanticHostClearStartBlocked()
    func refreshContentSearchPanelPresentation()
    func semanticHostFolderSession(_ id: Int64) -> FolderSession?
    func semanticHostStoreFolderSession(_ session: FolderSession, for id: Int64)
}

/// `UserDefaults` est thread-safe (Foundation) mais pas `Sendable`.
/// La closure de plafond de workers est invoquée hors du MainActor.
struct SemanticBatteryPolicyReader: @unchecked Sendable {
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
    }

    func skipAnalysisOnBattery() -> Bool {
        SemanticAnalysisPolicyStorage.load(from: defaults).skipAnalysisOnBattery
    }
}
