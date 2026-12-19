import Combine
import CullingCore
import Foundation

/// La portée de la grille (vue exclusive, slice 007) : filtre par mot-clé, collection intelligente ou manuelle,
/// personne, période, vue des notes. **Une seule à la fois.** Tient l'état de la vue active, ses photos et les
/// observations du catalogue qui les gardent exactes ; `AppModel` décide quand entrer et sortir, recalcule la
/// grille et gère la sélection.
@MainActor
final class ViewScopeModel: ObservableObject {
    /// Filtre actif de la bibliothèque affichée (`nil` : bibliothèque entière).
    @Published private(set) var keywordFilter: KeywordFilter?
    /// Collection **sélectionnée** : son filtre est appliqué ET la personne l'a choisie dans la
    /// barre latérale (ou vient de la créer). Un filtre ordinaire (liste des mots-clés) la
    /// laisse à `nil`. Toute autre façon de changer ou de retirer le filtre l'efface.
    @Published private(set) var activeCollectionID: Int64?
    /// Photos présentes de la collection **manuelle** affichée : la portée de la grille.
    /// Non nil **seulement** quand la collection active est manuelle ; alors `keywordFilter == nil`.
    @Published private(set) var memberPhotoIDs: Set<Int64>?
    /// Vue d'une personne : **exclusive** (ni filtre, ni collection). `nil` : aucune.
    @Published private(set) var activePerson: ActivePerson?
    /// Vue d'une période : **exclusive** (ni filtre, ni collection, ni personne). `nil` : aucune.
    @Published private(set) var activePeriod: PeriodSelection?
    /// Filtre de note en cours. Il n'est pas restauré au relancement.
    @Published private(set) var activeNoteFilter: NoteFilterChoice?
    /// Règle de la collection intelligente combinée affichée (slice 024), `nil` sinon. C'est la vue, pas un filtre.
    @Published private(set) var ruleCriteria: FilterCriteria?
    /// Photos de la bibliothèque qui portent le nom de la personne affichée.
    private(set) var personPhotoIDs: Set<Int64> = []
    /// Photos de la bibliothèque qui portent le mot-clé du filtre actif.
    private(set) var filteredPhotoIDs: Set<Int64> = []
    private var filterSubscription: CatalogSubscription?
    private var memberSubscription: CatalogSubscription?
    private var personSubscription: CatalogSubscription?

    /// La vue active, relue dans les propriétés publiées : **une seule source de vérité**, que seul
    /// `replace(with:)` remplace d'une vue à l'autre et que les observations tiennent à jour.
    var current: ViewScope {
        if let criteria = ruleCriteria, let id = activeCollectionID {
            return .rule(id: id, criteria: criteria, keywordIDs: filteredPhotoIDs)
        }
        if let filter = keywordFilter {
            return .keyword(filter, ids: filteredPhotoIDs, collectionID: activeCollectionID)
        }
        if let members = memberPhotoIDs, let id = activeCollectionID {
            return .manualCollection(id: id, memberIDs: members)
        }
        if let person = activePerson {
            return .person(person, ids: personPhotoIDs)
        }
        if let selection = activePeriod {
            return .period(selection)
        }
        if let note = activeNoteFilter {
            return .note(note)
        }
        return .library
    }

    /// Remet à zéro **tout** l'état de vue : observations annulées, filtre, collection, membres, personne.
    /// Ne recalcule pas la grille (l'appelant le fait, en une fois).
    func clear() {
        filterSubscription = nil
        memberSubscription = nil
        personSubscription = nil
        keywordFilter = nil
        filteredPhotoIDs = []
        memberPhotoIDs = nil
        activePerson = nil
        personPhotoIDs = []
        activePeriod = nil
        activeNoteFilter = nil
        ruleCriteria = nil
        activeCollectionID = nil
    }

    /// Remet l'état à zéro puis installe celui de la nouvelle vue. Ne recalcule pas la grille.
    func replace(with scope: ViewScope) {
        clear()
        switch scope {
        case .library:
            break
        case let .keyword(filter, ids, collectionID):
            keywordFilter = filter
            filteredPhotoIDs = ids
            activeCollectionID = collectionID
        case let .manualCollection(id, members):
            memberPhotoIDs = members
            activeCollectionID = id
        case let .person(person, ids):
            activePerson = person
            personPhotoIDs = ids
        case let .period(selection):
            activePeriod = selection
        case let .note(choice):
            activeNoteFilter = choice
        case let .rule(id, criteria, keywordIDs):
            ruleCriteria = criteria
            filteredPhotoIDs = keywordIDs
            activeCollectionID = id
        }
    }

    /// La collection devient (ou cesse d'être) la vue active, sans toucher au reste de l'état.
    func setActiveCollectionID(_ id: Int64?) {
        activeCollectionID = id
    }

    func setFilteredPhotoIDs(_ ids: Set<Int64>) {
        filteredPhotoIDs = ids
    }

    func setMemberPhotoIDs(_ ids: Set<Int64>) {
        memberPhotoIDs = ids
    }

    func setPersonPhotoIDs(_ ids: Set<Int64>) {
        personPhotoIDs = ids
    }

    /// La vue ouverte garde l'orthographe la plus fréquente.
    func setActivePersonDisplayName(_ name: String) {
        activePerson?.displayName = name
    }

    /// Garde l'observation qui tient la vue exacte ; la précédente du même genre est annulée.
    func keepFilterObservation(_ subscription: CatalogSubscription?) {
        filterSubscription = subscription
    }

    func keepMemberObservation(_ subscription: CatalogSubscription?) {
        memberSubscription = subscription
    }

    func keepPersonObservation(_ subscription: CatalogSubscription?) {
        personSubscription = subscription
    }
}
