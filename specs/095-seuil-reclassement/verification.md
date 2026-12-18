# Vérification : 095 abaisser le seuil du reclassement immédiat

Date : 2026-12-18.

## Tests (SC-001)

Dans `ContentSearchRankingCharacterizationTests`, 450 photos dont « garder » sur une partie, budget par défaut :

| Test | Seuil 12 000 (avant) | Seuil 250 (après) |
|---|---|---|
| `testDefaultBudgetSendsAFilterLeavingMoreThan250EntriesToTheBackground` (300 entrées) | **rouge** : immédiat, aucun classement en tâche de fond | vert |
| `testDefaultBudgetRanksAFilterLeaving250EntriesOrFewerImmediately` (200 entrées) | vert (garde-fou) | vert |

Premier jet du garde-fou : il vérifiait aussi 200 photos affichées. Le classement immédiat utilise le vrai calcul, et les photos synthétiques n'ont pas de vecteur : 1 seule photo s'affichait. Cette assertion était étrangère au seuil ; elle a été remplacée par « un résultat est affiché ».

`ContentSearchRankingRouteTests` : budget par défaut du test aligné sur 250.

## Passe complète (SC-003)

`./Scripts/test.sh full`, 2026-12-18 : **2 695 réussis, 90 sautés, 0 échec** (2 785 tests ; +2).

## Mesure (SC-002)

Banc `ContentSearchRankingMeasureTests`, étendu par cette slice :

- chaque sens du filtre « garder » est mesuré à part (posé, puis retiré) ;
- le filtre est aussi mesuré sans recherche ;
- le budget se règle par `MEDIAHUB_MEASURE_SEARCH_BUDGET` ;
- le classement immédiat seul est mesuré selon le nombre d'entrées.

Release, fenêtre affichée. Valeurs : plus long blocage médian, en ms, sur 2 passes.

| n | Sens | Sans recherche | Seuil 12 000 | Seuil 250 | Écart à « sans recherche », seuil 250 |
|---|---|---|---|---|---|
| 10 000 | posé (3 334 entrées) | 51 ; 55 | 185 | 60 ; 49 | +9 ; −6 |
| 10 000 | retiré (10 001) | 48 ; 47 | 417 | 58 ; 61 | +10 ; +14 |
| 30 000 | posé (10 001) | 60 ; 60 | 458 | 70 ; 58 | +10 ; −2 |
| 30 000 | retiré (30 001) | 58 ; 58 | 59 | 64 ; 61 | +6 ; +3 |

**SC-002 tenu** : écart de +14 ms au plus, pour une limite de 20.

### Ce que ça coûte

Le résultat classé arrive un peu plus tard quand le filtre réduit la vue, car le calcul passe en tâche de fond. La grille montre brièvement « classement en cours ».

| n, filtre posé | Seuil 12 000 | Seuil 250 |
|---|---|---|
| 10 000 | 181 ms | 201 ; 212 ms |
| 30 000 | 452 ms | 501 ; 527 ms |

### Choix de 250

Classement immédiat seul, médiane :

| Entrées | 100 | 250 | 500 | 1 000 | 2 000 | 4 000 |
|---|---|---|---|---|---|---|
| 10 000 photos | 7,7 | 12,2 | 21,7 | 37,3 | 71,1 | 140,0 |
| 30 000 photos | 10,6 | 15,4 | 23,7 | 40,2 | 75,3 | 147,3 |

La tâche de fond ajoute 8 à 13 ms de blocage (mesure avec le seuil à 0). À 250 entrées, le classement immédiat coûte autant et évite le passage par « classement en cours ».

### Objectif « moins de 50 ms »

Il est hors d'atteinte en absolu : changer de filtre sans recherche bloque déjà 47 à 60 ms (grille et dessin de la fenêtre). L'objectif retenu est donc un écart de 20 ms au plus avec le filtre sans recherche. Ce plancher relève d'une autre slice.

## Contrôle manuel (SC-004)

Fait par l'auteur le 2026-12-18 : pendant une recherche dans une grande bibliothèque, poser et retirer un filtre. **OK.** L'objectif exprimé en écart au filtre sans recherche est accepté.
