# Data Model: Isoler la portée et la projection de la bibliothèque

Aucune donnée persistée nouvelle. Valeurs en mémoire, sur l'acteur principal.

## LibraryProjection.Input

| Champ | Type | Source dans `AppModel` |
|---|---|---|
| `photos` | `[Photo]` | `photos` |
| `scope` | `ViewScope` | `currentScope` |
| `periodIndex` | `PeriodIndex` | `periodIndex` |
| `filters` | `FilterCriteria` | `filters` |
| `filterKeywordIDs` | `Set<Int64>` | `filterKeywordIDs` |
| `decisions` | `[Int64: PhotoDecision]` | `decisions` |
| `displayedNote` | `(Int64) -> DisplayedNote` | `displayedNote(for:)` |
| `capturePairs` | `[StoredCapturePair]` | `capturePairs`, relus juste avant |
| `sortDirection` | `LibrarySortDirection` | `sortDirection` |

Contraintes : la portée est appliquée seule, puis les filtres par ET (filtres vides → pas de filtrage). `displayedNote` n'est appelée que si un critère la demande.

## LibraryProjection.Base

| Champ | Sens |
|---|---|
| `entries` | entrées non classées, dans l'ordre du sens de tri ; couples complets regroupés |
| `photos` | photo de chaque entrée (identité), même ordre |
| `resultFileCount` | fichiers du résultat filtré, avant regroupement en couples |

## Classement (entrée de `ranked`)

| Champ | Sens |
|---|---|
| `entries` | entrées de base |
| `order` | identités classées, dans l'ordre du classement ; identités absentes ignorées |
| `pathSort` | tri de session ; `nil` ou `.proximity` → ordre du classement |
| `photos` | photos de la bibliothèque, pour chemin et publication |

Sortie : `(entries, photos)` réordonnés. Liste éventuellement vide ; l'appelant décide de l'appliquer.

## Remappage de sélection (entrée de `selection`)

| Champ | Sens |
|---|---|
| `current` | `SelectionState` courant |
| `viewChanged` | `pendingViewChange` |
| `previous`, `next` | entrées non classées avant/après |
| `displayed` | identités affichées après classement |

Règle : sans changement de vue, `SelectionTransition.remap` de toute la sélection. Avec changement de vue, remap de la principale seule puis `SelectionRules.afterViewChange` sur `displayed`.
