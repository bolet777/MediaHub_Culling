import CullingCore

/// La vue de la bibliothèque affichée : **une seule à la fois**, jamais une combinaison.
///
/// Une valeur de `ViewScope` est ce qu'on **donne** à `AppModel.replaceScope(with:)` pour changer de vue ; la vue
/// active se relit dans les propriétés publiées de `ViewScopeModel` (`keywordFilter`, `memberPhotoIDs`, `activePerson`,
/// `activeCollectionID`…), que les observations tiennent à jour. Voir `specs/007-year-month-navigation/contracts/vue-exclusive.md`.
enum ViewScope {
    /// Toute la bibliothèque.
    case library
    /// Un filtre par mot-clé ; `collectionID` non nil quand il est celui d'une collection intelligente.
    case keyword(KeywordFilter, ids: Set<Int64>, collectionID: Int64?)
    /// Une collection manuelle : ses photos présentes.
    case manualCollection(id: Int64, memberIDs: Set<Int64>)
    /// Une personne : les photos de son nombre.
    case person(ActivePerson, ids: Set<Int64>)
    /// Une année, un mois, « Sans mois » ou « Hors structure » : les photos classées par `PeriodIndex`
    /// (en mémoire, **sans observation** : l'index suit `photos`).
    case period(PeriodSelection)
    /// Filtre sur la note affichée. Le choix n'est pas enregistré.
    case note(NoteFilterChoice)
    /// Collection intelligente à règle combinée (slice 024) : les photos qui satisfont ses critères ;
    /// `keywordIDs` : photos de son mot-clé (vide sans critère de mot-clé).
    case rule(id: Int64, criteria: FilterCriteria, keywordIDs: Set<Int64>)
}
