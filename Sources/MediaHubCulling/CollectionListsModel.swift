import Combine
import CullingCore

/// Listes de collections de la bibliothèque affichée et collections de la photo sélectionnée (chantier C3,
/// extrait d'`AppModel`) : collections intelligentes (slice 004), manuelles (slice 005) et appartenances.
/// Lues dans le catalogue, jamais une copie de photos ; chaque réponse vérifie qu'elle vise encore la
/// bibliothèque et la photo affichées. Les feuilles (nom, suppression, oubli) restent dans `AppModel`.
@MainActor
final class CollectionListsModel: ObservableObject {
    /// Collections intelligentes de la bibliothèque affichée, avec leur nombre (slice 004).
    /// Lues dans le catalogue ; jamais une copie de photos.
    @Published private(set) var collections: [CollectionSummary] = []
    /// Collections **manuelles** de la bibliothèque affichée (slice 005) : nombre de photos
    /// présentes (exact, jamais provisoire) et membres introuvables, lus dans le catalogue.
    @Published private(set) var manualCollections: [ManualCollectionSummary] = []
    /// Collections manuelles qui contiennent la photo sélectionnée (jamais celles d'une autre photo).
    @Published private(set) var membershipCollectionIDs: Set<Int64> = []

    private var collectionSubscription: CatalogSubscription?
    private var manualCollectionSubscription: CatalogSubscription?
    private var membershipSubscription: CatalogSubscription?
    private var membershipPhotoID: Int64?

    /// Observe les deux listes de `libraryID`. `isDisplayed` dit, à chaque réponse, si la bibliothèque est
    /// encore affichée ; `onManual` reçoit la liste manuelle après qu'elle a été adoptée.
    func observe(
        catalog: Catalog, libraryID: Int64,
        isDisplayed: @escaping @MainActor (Int64) -> Bool,
        onManual: @escaping @MainActor ([ManualCollectionSummary]) -> Void
    ) {
        // Collections intelligentes de CETTE bibliothèque : une seule observation pour la liste
        // et les nombres. Une relance de la même bibliothèque la recrée sans vider la liste.
        collectionSubscription = catalog.observeCollections(inLibrary: libraryID) { [weak self] summaries in
            guard let self, isDisplayed(libraryID) else { return }
            self.collections = summaries
        }
        // Collections manuelles de CETTE bibliothèque : liste, nombres et introuvables en une observation.
        manualCollectionSubscription = catalog.observeManualCollections(inLibrary: libraryID) { [weak self] summaries in
            guard let self, isDisplayed(libraryID) else { return }
            self.manualCollections = summaries
            onManual(summaries)
        }
    }

    /// Relit la liste et les nombres tout de suite après une écriture : l'interface n'attend
    /// pas l'observation pour montrer la collection créée, renommée ou supprimée.
    func refreshNow(catalog: Catalog, libraryID: Int64) {
        if let summaries = try? catalog.collectionSummaries(inLibrary: libraryID) { collections = summaries }
        if let manual = try? catalog.manualCollectionSummaries(inLibrary: libraryID) { manualCollections = manual }
    }

    /// Relit les collections qui contiennent `photoID` : seulement celles de CETTE photo, jamais celles de la
    /// sélection précédente. `isCurrent` dit, à chaque réponse, si la photo et la bibliothèque sont encore
    /// celles qui sont affichées.
    func followMembership(
        of photoID: Int64?, libraryID: Int64?, catalog: Catalog?,
        isCurrent: @escaping @MainActor (_ photoID: Int64, _ libraryID: Int64) -> Bool
    ) {
        membershipSubscription = nil
        membershipCollectionIDs = []
        membershipPhotoID = nil
        guard let catalog, let libraryID, let photoID else { return }
        membershipCollectionIDs = Set((try? catalog.collectionIDs(containingPhoto: photoID, inLibrary: libraryID)) ?? [])
        membershipPhotoID = photoID
        membershipSubscription = catalog.observeCollectionIDs(containingPhoto: photoID, inLibrary: libraryID) { [weak self] ids in
            guard let self, isCurrent(photoID, libraryID) else { return }
            self.membershipCollectionIDs = Set(ids)
        }
    }

    /// Relit tout de suite, après une écriture : l'interface n'attend pas l'observation.
    func refreshMembershipNow(catalog: Catalog, libraryID: Int64, photoID: Int64) {
        if let ids = try? catalog.collectionIDs(containingPhoto: photoID, inLibrary: libraryID) {
            membershipCollectionIDs = Set(ids)
        }
    }

    /// La collection (intelligente ou manuelle) de cet identifiant : les identifiants viennent
    /// de la même table, sans collision.
    func knownCollection(id: Int64) -> PhotoCollection? {
        collections.first(where: { $0.id == id })?.collection
            ?? manualCollections.first(where: { $0.id == id })?.collection
    }

    /// Collections manuelles qui contiennent la photo sélectionnée, par nom.
    var selectedPhotoCollections: [ManualCollectionSummary] {
        manualCollections.filter { membershipCollectionIDs.contains($0.id) }
    }

    /// Bibliothèque quittée ou retirée : plus aucune observation, listes vides.
    func reset() {
        collectionSubscription = nil
        manualCollectionSubscription = nil
        membershipSubscription = nil
        membershipPhotoID = nil
        collections = []
        manualCollections = []
        membershipCollectionIDs = []
    }

    func stopObserving() {
        collectionSubscription = nil
        manualCollectionSubscription = nil
        membershipSubscription = nil
    }
}
