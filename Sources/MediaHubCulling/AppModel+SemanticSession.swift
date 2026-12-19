import CullingCore
import CullingMedia
import Foundation

// MARK: - Hôte de la session d'analyse (slice 067)

extension AppModel: SemanticSessionHost {
    var semanticHostCatalog: Catalog? { catalog }
    var semanticHostAccess: LibraryAccess? { access }
    var semanticHostIsUsable: Bool { fatalError == nil }

    func semanticHostListsLibrary(_ id: Int64) -> Bool {
        libraryList.libraries.contains { $0.id == id }
    }

    var semanticHostModelIsReadyForIndexing: Bool {
        if semanticServices.configuration.activeVectorSpace.isSimulated { return true }
        if case .ready = semanticModel.contentSearchModelAvailability { return true }
        if case .ready = semanticModelReadiness { return true }
        return false
    }

    func semanticHostClearStartBlocked() {
        contentSearchState.setAnalysisStartBlocked(nil)
    }

    func semanticHostFolderSession(_ id: Int64) -> FolderSession? {
        sessions[id]
    }

    func semanticHostStoreFolderSession(_ session: FolderSession, for id: Int64) {
        sessions[id]?.stop()
        sessions[id] = session
    }
}

// MARK: - Façade : les vues, les autres extensions et les tests gardent les mêmes noms

extension AppModel {
    var semanticIndexingStatus: SemanticIndexingStatus { semanticSession.status }

    var isSemanticResumeDespiteSystemConfirmationPresented: Bool {
        get { semanticSession.isResumeDespiteSystemConfirmationPresented }
        set { semanticSession.isResumeDespiteSystemConfirmationPresented = newValue }
    }

    func applySemanticIndexingStatus(_ status: SemanticIndexingStatus) { semanticSession.publish(status) }

    func startSemanticIndexing(libraryID: Int64? = nil, clearingUserPause: Bool = true) {
        semanticSession.start(libraryID: libraryID, clearingUserPause: clearingUserPause)
    }

    func cancelSemanticIndexing(keepingModelReadiness: Bool = false) {
        semanticSession.cancel(keepingModelReadiness: keepingModelReadiness)
    }

    func semanticIndexingServicesWithPolicy(_ services: SemanticIndexingServices) -> SemanticIndexingServices {
        semanticSession.servicesWithPolicy(services)
    }

    func loadSemanticAnalysisPolicy() -> SemanticAnalysisPolicy { semanticSession.loadPolicy() }
    func setSemanticAutoAnalyzeEnabled(_ enabled: Bool) { semanticSession.setAutoAnalyzeEnabled(enabled) }
    func setSemanticSkipAnalysisOnBattery(_ enabled: Bool) { semanticSession.setSkipAnalysisOnBattery(enabled) }

    func scheduleSemanticAutoStartIfNeeded() { semanticSession.scheduleAutoStartIfNeeded() }
    func cancelSemanticAutoStartSchedule() { semanticSession.cancelAutoStartSchedule() }
    func cancelSemanticAutoStartFromUser() { semanticSession.cancelAutoStartFromUser() }
    func semanticAutoStartCountdownSeconds() -> Int? { semanticSession.autoStartCountdownSeconds() }
    func semanticAutoStartNoteModelReadinessChanged() { semanticSession.scheduleAutoStartIfNeeded() }

    func pauseSemanticAnalysis() { semanticSession.pause() }
    func resumeSemanticAnalysis() { semanticSession.resume() }
    func requestResumeSemanticAnalysisDespiteSystemConditions() { semanticSession.requestResumeDespiteSystemConditions() }
    func confirmResumeSemanticAnalysisDespiteSystemConditions() { semanticSession.confirmResumeDespiteSystemConditions() }
    func cancelResumeDespiteSystemConfirmation() { semanticSession.cancelResumeDespiteSystemConfirmation() }
    func tickSemanticSystemConditions() { semanticSession.tickSystemConditions() }
}
