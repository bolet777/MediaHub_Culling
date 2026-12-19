import Combine
import CullingCore
import Foundation

/// La barre de filtres combinables (slice 024) et son champ de recherche : critères appliqués, texte du mode Nom,
/// brouillon du mode Contenu, mode et focus du champ, photos du critère de mot-clé et leur observation.
/// `AppModel` décide quand les changer, recalcule la grille, gère le panneau « Filtres » et la recherche par contenu.
@MainActor
final class FilterBarModel: ObservableObject {
    /// Filtres combinables de la barre (slice 024) : **indépendants de la vue**, ils s'appliquent dans la vue
    /// courante (bibliothèque, collection, personne, période…). Non restaurés au relancement.
    @Published private(set) var filters = FilterCriteria()
    /// Texte tapé dans le champ de recherche, tel quel ; `filters.name` en est la forme normalisée.
    @Published private(set) var filterSearchText = ""
    /// Mode du champ : nom (filtre immédiat) ou contenu (validation à l'Entrée). Non persisté.
    @Published private(set) var filterSearchMode: ContentSearchFieldMode = .name
    /// Brouillon du mode Contenu : ne lance pas de recherche à la frappe.
    @Published private(set) var contentSearchDraftText = ""
    /// Le champ de recherche a le focus : la grille ne le lui reprend pas pendant la saisie.
    @Published private(set) var isFilterSearchFocused = false
    /// Photos qui portent le mot-clé du filtre de la barre (slice 024), tenues à jour par une observation.
    private(set) var filterKeywordIDs: Set<Int64> = []
    private var filterKeywordSubscription: CatalogSubscription?

    func setFilters(_ criteria: FilterCriteria) {
        filters = criteria
    }

    func setKeyword(_ components: [String]) {
        filters.keyword = components
    }

    func setKeywordIDs(_ ids: Set<Int64>) {
        filterKeywordIDs = ids
    }

    /// Garde l'observation qui tient le critère de mot-clé exact ; la précédente est annulée.
    func keepKeywordObservation(_ subscription: CatalogSubscription?) {
        filterKeywordSubscription = subscription
    }

    /// Le critère de mot-clé est retiré : plus d'observation, plus de photos.
    func dropKeywordObservation() {
        filterKeywordSubscription = nil
        filterKeywordIDs = []
    }

    /// Remet les filtres à zéro : observation, photos du mot-clé, texte du mode Nom, critères. Le mode, le brouillon
    /// Contenu et le focus restent.
    func discard() {
        dropKeywordObservation()
        filterSearchText = ""
        filters = FilterCriteria()
    }

    /// Texte du champ en mode Nom. `false` : refusé (autre mode) ou inchangé.
    func takeSearchText(_ text: String) -> Bool {
        guard filterSearchMode == .name else { return false }
        // Le champ réécrit parfois le même texte (perte ou prise de focus) : ce n'est pas une saisie.
        guard text != filterSearchText else { return false }
        filterSearchText = text
        return true
    }

    func clearSearchText() {
        filterSearchText = ""
    }

    /// Brouillon du mode Contenu. `false` : refusé (autre mode) ou inchangé.
    func takeDraftText(_ text: String) -> Bool {
        guard filterSearchMode == .content else { return false }
        guard text != contentSearchDraftText else { return false }
        contentSearchDraftText = text
        return true
    }

    func setDraftText(_ text: String) {
        contentSearchDraftText = text
    }

    /// `false` : le mode était déjà celui-là.
    func switchMode(_ mode: ContentSearchFieldMode) -> Bool {
        guard mode != filterSearchMode else { return false }
        filterSearchMode = mode
        return true
    }

    /// Changement de bibliothèque : le champ revient au mode Nom, sans brouillon Contenu.
    func resetMode() {
        filterSearchMode = .name
        contentSearchDraftText = ""
    }

    /// `false` : le focus était déjà celui-là.
    func focus(_ focused: Bool) -> Bool {
        guard isFilterSearchFocused != focused else { return false }
        isFilterSearchFocused = focused
        return true
    }

    func unfocus() {
        isFilterSearchFocused = false
    }

    // MARK: ⌘F (slice 096)

    /// Incrémenté par Édition › Rechercher… : le champ de la barre d'outils prend le focus.
    @Published private(set) var searchFocusToken = 0

    func requestSearchFocus() {
        searchFocusToken &+= 1
    }
}
