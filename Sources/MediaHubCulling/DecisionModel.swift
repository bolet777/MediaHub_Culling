import Combine
import CullingCore
import CullingMedia
import Foundation

/// Chantier W5 : décisions de la bibliothèque affichée, étiquettes de choix (avancement, avis de la photo, attention),
/// révision des décisions écrites et message d'échec des gestes. `AppModel` décide, avance, groupe, planifie les
/// écritures d'étiquette et lance la synchronisation ; ce modèle garde ce que les vues affichent.
@MainActor
final class DecisionModel: ObservableObject {
    /// Décisions des photos de la bibliothèque affichée, telles que le
    /// catalogue les contient. Une photo absente du dictionnaire est « Sans
    /// décision ». Jamais une copie optimiste : elles viennent de l'observation.
    @Published private(set) var decisions: [Int64: PhotoDecision] = [:]
    @Published private(set) var pickSync: PickSyncStatus = .idle
    @Published private(set) var pickNotice: PickNotice?
    @Published private(set) var pickAttention = PickAttention()
    /// Échec d'enregistrement d'une décision (FR-019). Affiché par une bannière
    /// de la fenêtre, **non modale** : pas d'alerte, les raccourcis et les flèches
    /// continuent d'agir. Effacé par la prochaine décision enregistrée, par un
    /// changement de bibliothèque ou par la personne.
    @Published private(set) var decisionError: String?
    /// Augmente à chaque écriture de décision réussie. Une annulation plus ancienne est refusée.
    private(set) var decisionRevision = 0
    /// Décisions visibles dans la grille, pour lire d'abord leur fichier.
    let pickVisible = PickVisibleIDs()
    private(set) var visiblePickCache: [Int64] = []
    private var decisionSubscription: CatalogSubscription?
    private var pickAttentionSubscription: CatalogSubscription?

    /// Les décisions se lisent sur les photos de la bibliothèque, quel que
    /// soit son état : une bibliothèque absente garde ses décisions lisibles.
    /// `onDecisions` suit chaque publication (grille, avis de la photo).
    func observe(
        catalog: Catalog, libraryID: Int64, isDisplayed: @escaping (Int64) -> Bool,
        onDecisions: @escaping () -> Void
    ) {
        decisionSubscription = catalog.observeDecisions(inLibrary: libraryID) { [weak self] decisions in
            guard let self, isDisplayed(libraryID) else { return }
            self.decisions = decisions
            onDecisions()
        }
        pickAttentionSubscription = catalog.observePickAttention(inLibrary: libraryID) { [weak self] attention in
            guard let self, isDisplayed(libraryID) else { return }
            self.pickAttention = attention
        }
    }

    /// Oublie l'avancement, l'avis et l'attention des étiquettes, et leur observation.
    func resetPicks() {
        pickSync = .idle
        pickNotice = nil
        pickAttention = PickAttention()
        pickAttentionSubscription = nil
    }

    func dropDecisionObservation() {
        decisionSubscription = nil
    }

    func clearDecisions() {
        decisions = [:]
    }

    func stopObserving() {
        decisionSubscription = nil
        pickAttentionSubscription = nil
    }

    func setPickSync(_ status: PickSyncStatus) {
        pickSync = status
    }

    /// Relit l'avis de la photo affichée ; sans catalogue ou sans photo, aucun avis.
    func refreshPickNotice(catalog: Catalog?, photoID: Int64?) {
        guard let catalog, let id = photoID else {
            pickNotice = nil
            return
        }
        pickNotice = (try? catalog.pickStatus(forPhoto: id)).flatMap(PickNotice.make)
    }

    func setDecisionError(_ text: String?) {
        decisionError = text
    }

    func advanceRevision() {
        decisionRevision += 1
    }

    /// Photos visibles de la grille, lues d'abord par la synchronisation des étiquettes.
    func noteVisiblePhotos(_ ids: [Int64]) {
        guard ids != visiblePickCache else { return }
        visiblePickCache = ids
        pickVisible.set(ids)
    }
}
