# Vérification : 094 extraire le classement de la recherche par contenu

Date : 2026-12-18.

## Caractérisation, avant l'extraction

`ContentSearchRankingCharacterizationTests` : 8 tests, tous verts sur le code d'avant (`61d5ef8`).

| Test | Trajet décrit |
|---|---|
| `testBelowBudgetWithCachedCorpusRerankSynchronously` | sous le budget, corpus en cache : classement immédiat, sans « recherche en cours » |
| `testAboveBudgetRerankAsynchronously` | au-dessus du budget : classement en tâche de fond |
| `testAtBudgetStillRanksSynchronously` | au budget exact : immédiat (budget inclusif) |
| `testForgottenCorpusRerankAsynchronouslyEvenBelowBudget` | corpus oublié : en tâche de fond, même sous le budget |
| `testSameEntriesDoNotRerank` | mêmes entrées : ni classement ni publication |
| `testImmediateAndBackgroundRankingGiveTheSameResultForTheSameEntries` | équivalence : même ordre, mêmes rangs, scores et couverture |
| `testShowMoreBeyondRankedEntriesRerankAsynchronouslyAndKeepsTheWindow` | « 200 de plus » au-delà des entrées classées : tâche de fond, limite de parcours 400, fenêtre gardée |
| `testShowMoreWithinRankedEntriesOnlyRecomputesTheGrid` | « 200 de plus » dans les entrées classées : grille élargie tout de suite ; tout visible : rien |

### Sabotages, sur le code d'avant

| Sabotage | Résultat |
|---|---|
| budget comparé avec `>=` | 1 test échoue |
| classement immédiat supprimé | 2 tests |
| saut « mêmes entrées » supprimé | 4 tests |
| « 200 de plus » toujours en tâche de fond | 1 test |
| présentation non gardée après « 200 de plus » | 1 test |
| vecteur inversé dans le classement immédiat | le test d'équivalence échoue (ordre inversé) |

Stabilité : 3 passes de la caractérisation, de `ContentSearchExplorationBehaviorTests` et de `ContentSearchModelTests`, 0 échec.

## Après l'extraction

- `ContentSearchRanking.swift` (229 lignes) : décision pure `route(...)` (`.none / .synchronous / .asynchronous`), `covers(...)`, `reconcile(...)`, les deux classements et leur calcul commun `compute(...)`, la disponibilité (`readiness(...)`).
- **SC-001** : caractérisation verte, sans changer une assertion. Seule la ligne qui abaisse le budget a changé (2 tests).
- `ContentSearchRankingRouteTests` : 9 tests directs de la décision, sans `AppModel`. L'un vérifie que le corpus n'est pas lu quand la grille est déjà classée.
- **FR-003** : la disponibilité était recopiée 4 fois. Elle est calculée une fois (`ContentSearchRanking.readiness`, façade `contentSearchReadiness`).
- **FR-004** : aucune des 4 propriétés ne reste dans `AppModel`.
  - `rankedEntryIDs` : privée dans `ContentSearchRanking`.
  - `latestCorpusToken` : `private(set)`, écrite par `recordCorpusToken(_:)`.
  - `corpusCache` : constante de `ContentSearchRanking`, lue par la recherche de photos semblables.
  - `synchronousEntryBudget` : réglable, pour les tests.
  - Tests touchés, accès seulement : `ContentSearchHeaderLayoutTests`, `ContentSearchLimitsLayoutTests`, `ContentSearchStatusLineLayoutTests` (jeton), `ContentSearchCorpusCacheTests` (compteur du cache), `ContentSearchExplorationBehaviorTests` (budget).
- **FR-006** : aucun membre privé d'`AppModel` élargi.
  - Un essai de déplacement des façades vers `AppModel+ContentSearchRanking.swift` demandait de rendre internes `capturePairs`, `discoveryIsRunning` et `projectionInput`. Il a été abandonné.
- Lectures gardées paresseuses : comme avant, le catalogue n'est lu (`catalogInstanceID`) que si le jeton du corpus est connu et que la grille n'est pas déjà classée.

## Lignes (SC-002)

| | Avant | Après |
|---|---|---|
| `AppModel.swift` | 5 134 | 5 009 (−125) |
| `ContentSearchRanking.swift` | — | 229 |
| `Sources/`, total | | +282 / −190 |

**SC-002 n'est pas atteint** : −125 lignes au lieu de −150. Les 75 lignes de façades restantes lisent 3 membres privés d'`AppModel`. Les sortir aurait élargi ces membres, ce que FR-006 interdit.

**Écart accepté par l'auteur le 2026-12-18** : on ne rend pas de membres privés accessibles pour gagner des lignes.

## Passe complète (SC-003)

`./Scripts/test.sh full`, 2026-12-18 : **2 693 réussis, 90 sautés, 0 échec** (2 783 tests). C'est 18 tests de plus qu'en 093 : 8 de caractérisation, 9 de décision, et la mesure (sautée hors `CULLING_MEASURE_TESTS=1`).

## Mesure, fenêtre affichée (SC-005)

`CULLING_MEASURE_TESTS=1 swift test -c release -Xswiftc -enable-testing --filter ContentSearchRankingMeasureTests`.

- Photos synthétiques avec vecteur dans l'index ; une sur trois porte « garder ».
- Par taille : 6 recherches validées, et 12 changements du filtre « garder » (posé, puis retiré).
- Avec le filtre, il reste 3 334 entrées à 10 000 photos, 10 001 à 30 000 : les deux restent sous le budget, donc classement immédiat. Sans le filtre, 30 001 entrées : au-dessus, donc tâche de fond.
- La passe « avant 3 » a été faite dans un worktree propre à `61d5ef8`, puis la passe « après 3 » juste derrière, pour écarter la dérive de la machine.

Médianes en ms.

| n | Mesure | Avant 1 | Avant 2 | Avant 3 | Après 1 | Après 2 | Après 3 |
|---|---|---|---|---|---|---|---|
| 10 000 | recherche → résultat | 426 | 426 | 435 | 426 | 431 | 438 |
| 10 000 | plus long blocage, recherche | 28 | 29 | 30 | 30 | 30 | 40 |
| 10 000 | appel du filtre | 400 | 389 | 406 | 401 | 399 | 388 |
| 30 000 | recherche → résultat | 1 229 | 1 265 | 1 245 | 1 246 | 1 255 | 1 246 |
| 30 000 | plus long blocage, recherche | 29 | 31 | 39 | 28 | 39 | 29 |
| 30 000 | appel du filtre | 440 | 440 | 447 | 448 | 447 | 443 |
| 30 000 | filtre → résultat | 1 267 | 1 244 | 1 266 | 1 263 | 1 265 | 1 274 |

Pas plus lent. L'écart de +8 ms vu sur l'appel du filtre à 30 000 (passes 1 et 2) a disparu en passe intercalée (447 avant, 443 après).

### Constat hors périmètre

Changer de filtre pendant une recherche bloque le fil principal environ **400 ms**, à 10 000 comme à 30 000 photos, avant comme après. Sous le budget de 12 000 entrées, le reclassement se fait sur le fil principal. Rien n'a été changé ici. Noté au suivi de `specs/README.md` : petite slice à proposer, abaisser le budget, mesuré avec `ContentSearchRankingMeasureTests`, objectif moins de 50 ms de plus long blocage.

## Contrôle manuel (SC-004)

Fait par l'auteur le 2026-12-18 : une recherche par contenu, un filtre pendant le résultat, « 200 de plus », retrait de la pastille. **OK sur les 4 points.**
