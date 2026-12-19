import Combine
import CullingCore
import CullingMedia
import Foundation
import SwiftUI

/// Chantier C10 : état restant de la recherche par contenu, autour du contrôleur de requête (qui reste une référence
/// d'`AppModel`) : tri de session, volets, panneau d'état et sa mécanique, panneau bloquant fermé, message d'analyse
/// refusée, jeton figé, relève du jeton pendant l'analyse, classement, encodeur et découpeur de requête.
@MainActor
final class ContentSearchModel: ObservableObject {
    @Published private(set) var contentSearchSessionSort: ContentSearchSessionSortOrder?
    /// Liés par les vues (`popover`, `sheet`) : modifiables directement.
    @Published var isContentSearchDetailsPresented = false
    @Published var isContentSearchLimitsPresented = false
    /// Panneau bloquant sous le champ en mode Contenu. Recalculé hors du `body` SwiftUI.
    @Published private(set) var contentSearchPanelPresentation: ContentSearchPanelPresentation?
    @Published private(set) var contentSearchAnalysisStartBlockedMessage: String?
    private var contentSearchPanelRefreshGeneration = 0
    private var contentSearchPanelLastRefresh: CFAbsoluteTime = 0
    private(set) var contentSearchBlockingPanelDismissed = false
    /// Jeton du corpus figé à la requête : un écart dit que des photos ont été analysées depuis.
    private(set) var contentSearchFrozenCorpusToken: SemanticIndex.CorpusInvalidationToken?
    private var contentSearchFrozenTokenCaptureGeneration: UInt64 = 0
    private var contentSearchCorpusTokenPollTask: Task<Void, Never>?
    private var contentSearchLastCorpusTokenPoll: CFAbsoluteTime = 0
    let contentSearchRanking = ContentSearchRanking()
    private(set) var contentSearchTextEncoder: (any SemanticTextEncoding)?
    private(set) var contentSearchQueryTokenizer: (any ContentQueryTokenizing)?

    func setSessionSort(_ sort: ContentSearchSessionSortOrder?) {
        contentSearchSessionSort = sort
    }

    func closeDetailsAndLimits() {
        isContentSearchDetailsPresented = false
        isContentSearchLimitsPresented = false
    }

    func setAnalysisStartBlocked(_ message: String?) {
        contentSearchAnalysisStartBlockedMessage = message
    }

    /// Recalcule le panneau d'état. Hors mode Contenu, il disparaît ; un état connu tout de suite est publié tout de
    /// suite ; sinon, s'il faut vérifier la vue, le calcul attend un tour et seul le dernier demandé est publié.
    func refreshPanel(
        contentMode: Bool,
        needsViewEligibilityCheck: () -> Bool,
        compute: @escaping (_ checkViewEligibility: Bool) -> ContentSearchPanelPresentation?
    ) {
        guard contentMode else {
            contentSearchPanelRefreshGeneration += 1
            if contentSearchPanelPresentation != nil { contentSearchPanelPresentation = nil }
            return
        }
        if let immediate = compute(false) {
            contentSearchPanelRefreshGeneration += 1
            contentSearchPanelPresentation = immediate
            return
        }
        guard needsViewEligibilityCheck() else {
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
            contentSearchPanelPresentation = compute(true)
        }
    }

    /// Les tests de mise en page posent chaque présentation du panneau.
    func testingSetPanelPresentation(_ presentation: ContentSearchPanelPresentation?) {
        contentSearchPanelPresentation = presentation
    }

    /// Cadence du panneau pendant l'analyse : au plus un recalcul par demi-seconde.
    func panelRefreshDue(at now: CFAbsoluteTime) -> Bool {
        guard now - contentSearchPanelLastRefresh >= 0.5 else { return false }
        contentSearchPanelLastRefresh = now
        return true
    }

    func dismissBlockingPanel() {
        contentSearchBlockingPanelDismissed = true
    }

    func reopenBlockingPanel() {
        contentSearchBlockingPanelDismissed = false
    }

    /// Capture le jeton du corpus ; une capture plus récente ou un effacement l'emporte.
    func captureFrozenCorpusToken(
        read: @escaping @MainActor () async throws -> SemanticIndex.CorpusInvalidationToken?
    ) {
        contentSearchFrozenTokenCaptureGeneration &+= 1
        let generation = contentSearchFrozenTokenCaptureGeneration
        Task { @MainActor [weak self] in
            guard let self, generation == self.contentSearchFrozenTokenCaptureGeneration else { return }
            if let token = try? await read() {
                guard generation == self.contentSearchFrozenTokenCaptureGeneration else { return }
                self.contentSearchFrozenCorpusToken = token
            }
        }
    }

    func clearFrozenCorpusToken() {
        contentSearchFrozenTokenCaptureGeneration &+= 1
        contentSearchFrozenCorpusToken = nil
    }

    /// Relève du jeton pendant l'analyse : au plus une par seconde.
    func corpusPollDue(at now: CFAbsoluteTime) -> Bool {
        guard now - contentSearchLastCorpusTokenPoll >= 1.0 else { return false }
        contentSearchLastCorpusTokenPoll = now
        contentSearchCorpusTokenPollTask?.cancel()
        return true
    }

    func keepCorpusPoll(_ task: Task<Void, Never>) {
        contentSearchCorpusTokenPollTask = task
    }

    func clearCorpusRuntimeState() {
        contentSearchRanking.forgetCorpus()
        contentSearchCorpusTokenPollTask?.cancel()
        contentSearchCorpusTokenPollTask = nil
        contentSearchLastCorpusTokenPoll = 0
    }

    func setQueryTokenizer(_ tokenizer: any ContentQueryTokenizing) {
        contentSearchQueryTokenizer = tokenizer
    }

    func setTextEncoder(_ encoder: any SemanticTextEncoding) {
        contentSearchTextEncoder = encoder
    }

    /// Libère l'encodeur de requête (mémoire du modèle) et oublie le découpeur.
    func releaseTextModel() {
        if let idle = contentSearchTextEncoder as? IdleUnloadingTextEncoder {
            idle.releaseResources()
        } else if let core = contentSearchTextEncoder as? CoreMLSemanticTextEncoder {
            core.releaseResources()
        }
        contentSearchTextEncoder = nil
        contentSearchQueryTokenizer = nil
    }
}

extension ContentSearchModel {
    /// Liaisons des volets pour `popover` et `sheet` : `AppModel` porte ce modèle en constante, `$model.…` ne
    /// peut donc pas les écrire.
    var detailsPresentedBinding: Binding<Bool> {
        Binding(get: { self.isContentSearchDetailsPresented }, set: { self.isContentSearchDetailsPresented = $0 })
    }

    var limitsPresentedBinding: Binding<Bool> {
        Binding(get: { self.isContentSearchLimitsPresented }, set: { self.isContentSearchLimitsPresented = $0 })
    }
}
