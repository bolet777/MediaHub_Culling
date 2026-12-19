import Combine
import CullingCore

/// Liste des personnes de la bibliothèque affichée (chantier A2, extrait d'`AppModel`). Sous-modèle observé : la
/// section « Personnes » de la barre latérale l'affiche ; `AppModel` relaie ses changements aux vues qui l'observent.
///
/// Une ligne par nom inscrit dans les fichiers, avec son nombre de photos, et les limites de lecture ; lues dans le
/// catalogue, jamais une copie de photos. La vue d'une personne (`activePerson`) est une portée,
/// tenue par `ViewScopeModel` ; ce type la reçoit seulement pour garder sa ligne.
@MainActor
final class PeopleListModel: ObservableObject {
    /// Nombre de lignes montrées tant que la liste n'est pas dépliée.
    static let collapsedRowCount = 8

    /// Personnes de la bibliothèque affichée (slice 006) : une ligne par nom inscrit dans les fichiers,
    /// nombre de photos, lues dans le catalogue ; jamais une copie de photos.
    @Published private(set) var people: [LibraryPerson] = []
    /// Limites de lecture des personnes (photos non lues, lecture potentiellement incomplète).
    @Published private(set) var readLimits = PeopleReadLimits()
    /// La section « Personnes » montre toutes ses lignes (dépliant sur place).
    @Published private(set) var isExpanded = false
    private var subscription: CatalogSubscription?
    private var limitsSubscription: CatalogSubscription?

    /// Lignes de la section : les personnes, plus la personne affichée si elle n'a plus de photo (nombre 0).
    func rows(keeping active: ActivePerson?) -> [LibraryPerson] {
        guard let active, !people.contains(where: { $0.nameKey == active.nameKey }) else { return people }
        return LibraryPerson.sort(people + [LibraryPerson(nameKey: active.nameKey, displayName: active.displayName, photoCount: 0)])
    }

    /// Lignes visibles : toutes si la liste est dépliée, sinon les premières.
    func visibleRows(keeping active: ActivePerson?) -> [LibraryPerson] {
        let rows = rows(keeping: active)
        return isExpanded ? rows : Array(rows.prefix(Self.collapsedRowCount))
    }

    func toggleExpanded() {
        isExpanded.toggle()
    }

    /// Lit les personnes de la bibliothèque et leurs limites, et les tient à jour tant que `isDisplayed(libraryID)`
    /// reste vrai. `onPeople` suit chaque nouvelle liste, après sa publication.
    func observe(
        catalog: Catalog, libraryID: Int64,
        isDisplayed: @escaping @MainActor (Int64) -> Bool,
        onPeople: @escaping @MainActor ([LibraryPerson]) -> Void
    ) {
        subscription = catalog.observePeople(inLibrary: libraryID) { [weak self] people in
            guard let self, isDisplayed(libraryID) else { return }
            self.people = people
            onPeople(people)
        }
        limitsSubscription = catalog.observePeopleReadLimits(inLibrary: libraryID) { [weak self] limits in
            guard let self, isDisplayed(libraryID) else { return }
            self.readLimits = limits
        }
    }

    /// Arrête de suivre le catalogue ; la liste affichée reste.
    func stopObserving() {
        subscription = nil
        limitsSubscription = nil
    }

    /// Changement de bibliothèque : plus d'observation, liste vide, repliée.
    func reset() {
        subscription = nil
        limitsSubscription = nil
        people = []
        readLimits = PeopleReadLimits()
        isExpanded = false
    }
}
