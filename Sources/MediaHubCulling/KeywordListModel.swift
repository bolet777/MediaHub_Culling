import Combine
import CullingCore

/// Liste des mots-clés de la bibliothèque affichée (chantier A1, extrait d'`AppModel`). Sous-modèle observé : la liste
/// au-dessus de la grille et la sous-partie « Mots-clés » du panneau « Filtres » l'affichent ; `AppModel` relaie ses
/// changements aux vues qui l'observent.
///
/// La liste n'est lue que tant qu'elle est ouverte. Son champ de recherche réduit la liste, jamais la grille.
/// Le focus de la grille et la bibliothèque affichée restent dans `AppModel`, qui ouvre et ferme la liste.
@MainActor
final class KeywordListModel: ObservableObject {
    /// La liste des mots-clés est ouverte au-dessus de la grille.
    @Published private(set) var isOpen = false
    /// Mots-clés de la bibliothèque, lus seulement tant que la liste est ouverte.
    @Published private(set) var keywords: [LibraryKeyword] = []
    /// Texte du champ de recherche de la liste : il réduit la liste, jamais la grille.
    @Published private(set) var searchText = ""
    private var subscription: CatalogSubscription?

    var visibleKeywords: [LibraryKeyword] {
        KeywordListSearch.filter(keywords, by: searchText)
    }

    /// Ouvre la liste et la lit dans le catalogue, puis la tient à jour tant qu'elle est ouverte et que
    /// `isDisplayed(libraryID)` reste vrai. Sans effet si elle est déjà ouverte.
    func open(catalog: Catalog, libraryID: Int64, isDisplayed: @escaping @MainActor (Int64) -> Bool) {
        guard !isOpen else { return }
        searchText = ""
        keywords = (try? catalog.keywords(inLibrary: libraryID)) ?? []
        isOpen = true
        subscription = catalog.observeKeywords(inLibrary: libraryID) { [weak self] keywords in
            guard let self, isDisplayed(libraryID), self.isOpen else { return }
            self.keywords = keywords
        }
    }

    /// Ferme la liste et oublie ce qu'elle a lu. `false` si elle était déjà fermée.
    @discardableResult
    func release() -> Bool {
        guard isOpen else { return false }
        isOpen = false
        subscription = nil
        keywords = []
        searchText = ""
        return true
    }

    func setSearchText(_ text: String) {
        searchText = text
    }

    /// Changement de bibliothèque : tout revient à l'état fermé, même déjà fermé.
    func reset() {
        subscription = nil
        isOpen = false
        keywords = []
        searchText = ""
    }

    /// Fermeture de l'application : l'observation s'arrête, l'état reste.
    func stopObserving() {
        subscription = nil
    }
}
