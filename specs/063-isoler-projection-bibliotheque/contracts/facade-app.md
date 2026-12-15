# Contrat : façade `AppModel` après 063

## `recomputeDisplayedPhotos()` — seul point d'application

1. `reloadCapturePairs()` (inchangé, lecture catalogue préexistante) ;
2. construire `LibraryProjection.Input` depuis l'état courant ;
3. `base = LibraryProjection.base(input)` ; `resultFileCount = base.resultFileCount` ;
4. classement contenu puis semblable, chacun pouvant remplacer `(entries, photos)` publiés ;
5. publier `browseEntries`, `displayedPhotos` ;
6. `LibraryProjection.selection(...)` avec `pendingViewChange` ;
7. effets inchangés : `pendingViewChange = false`, `applySelection`, `syncComparisonAfterGridChange`, panneau de recherche.

Ordre des publications observées identique à aujourd'hui : `browseEntries`, puis `displayedPhotos`, puis sélection. `resultFileCount` et `capturePairs` sont privés ; les lire avant ou après le calcul de base ne change rien d'observable.

## Classements

- `applyContentSearchRankingIfNeeded` : garde `syncContentSearchRanking`, la garde d'état et la fenêtre visible ; délègue le réordonnancement à `LibraryProjection.ranked` ; n'applique que si le résultat n'est pas vide.
- `applySimilarPhotoRankingIfNeeded` : garde la vérification de génération et `refreshRanking()`, le cas sans candidat comparable ; délègue le réordonnancement à `LibraryProjection.ranked`.

## Instantané de la recherche par contenu

`buildBrowseSnapshotForContentSearch` appelle `LibraryProjection.base` avec les couples déjà en mémoire, sans les relire, comme avant.

## Inchangé

`currentScope`, `replaceScope`, observations, viewer, comparaison, focus, propriétés publiées et leur visibilité.
