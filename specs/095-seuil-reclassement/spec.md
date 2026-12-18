# Feature Specification: Abaisser le seuil du reclassement immédiat

**Feature Branch**: `095-seuil-reclassement` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-18

**Status**: Close le 2026-12-18 (contrôle manuel réussi)

**Input**: suivi de la slice 094. Changer de filtre pendant une recherche par contenu bloque environ 400 ms. Demande de l'auteur : abaisser le seuil, mesuré avec `ContentSearchRankingMeasureTests`, objectif moins de 50 ms de blocage.

## Constat

Mesures du 2026-12-18, en release, fenêtre affichée. Le banc 094 a été étendu : chaque sens du filtre « garder » est mesuré à part, le budget se règle par `MEDIAHUB_MEASURE_SEARCH_BUDGET`, et le filtre est aussi mesuré sans recherche.

Plus long blocage du fil principal, médiane :

| Changement du filtre « garder » | 10 000 photos | 30 000 photos |
|---|---|---|
| Sans recherche (grille et dessin seuls) | 42–51 ms | 50–62 ms |
| Recherche, seuil 12 000, entrées sous le seuil | 185 ms (3 334 entrées) ; 417 ms (10 001) | 458 ms (10 001) |
| Recherche, seuil 12 000, entrées au-dessus | — | 59 ms (30 001) |
| Recherche, seuil 0, tout en tâche de fond | 55–59 ms | 57–70 ms |

Coût du classement immédiat seul, médiane :

| Entrées | 100 | 250 | 500 | 1 000 | 2 000 | 4 000 |
|---|---|---|---|---|---|---|
| 10 000 photos | 7,7 ms | 12,2 ms | 21,7 ms | 37,3 ms | 71,1 ms | 140,0 ms |
| 30 000 photos | 10,6 ms | 15,4 ms | 23,7 ms | 40,2 ms | 75,3 ms | 147,3 ms |

Le coût suit à peu près 5 ms + 34 ms par tranche de 1 000 entrées.

Conséquences :

- Les 400 ms viennent du classement immédiat, toléré jusqu'à 12 000 entrées.
- L'objectif de moins de 50 ms en absolu est hors d'atteinte : changer de filtre **sans** recherche bloque déjà 42 à 62 ms (grille et dessin de la fenêtre). L'objectif devient un écart au filtre sans recherche.
- La tâche de fond n'est pas gratuite : elle ajoute 8 à 13 ms au plancher et fait passer brièvement la grille par « classement en cours ». Le classement immédiat reste donc utile quand il coûte moins que cela, c'est-à-dire jusqu'à environ 250 entrées (12 à 15 ms).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Changer de filtre ne fige plus la fenêtre (Priority: P1)

Pendant une recherche par contenu, poser ou retirer un filtre ne bloque pas la fenêtre plus qu'un changement de filtre sans recherche, à 20 ms près. Au-dessus de 250 entrées, le reclassement part en tâche de fond. La grille montre alors « classement en cours » le temps du calcul, comme déjà au-dessus de 12 000.

**Acceptance Scenarios**:

1. **Given** une recherche affichée, **When** un filtre laisse plus de 250 entrées, **Then** le reclassement part en tâche de fond.
2. **Given** une recherche affichée, **When** un filtre laisse 250 entrées ou moins, **Then** le reclassement est immédiat, comme avant.

## Requirements *(mandatory)*

- **FR-001** : `ContentSearchRanking.synchronousEntryBudget` passe de 12 000 à **250**. Le commentaire donne la raison et la mesure.
- **FR-002** : rien d'autre ne change. Le calcul du classement, la décision et le chemin en tâche de fond restent ceux de la 094.

## Hors périmètre

- Rendre le classement immédiat moins coûteux. Aujourd'hui il rouvre l'index et refait le dictionnaire des photos à chaque appel ; c'est à mesurer séparément si besoin.
- Le plancher sans recherche (grille et dessin, 42 à 62 ms).

## Success Criteria *(mandatory)*

- **SC-001** : tests du budget par défaut :
  - 300 entrées filtrées : tâche de fond. Rouge d'abord sur le seuil 12 000 ;
  - 200 entrées filtrées : immédiat. Garde-fou, vert avant comme après.
- **SC-002** : mesure avec le budget par défaut, 10 000 et 30 000 photos, filtre posé et retiré. Le plus long blocage médian avec recherche ne dépasse pas celui sans recherche de plus de 20 ms.
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : contrôle manuel : pendant une recherche dans une grande bibliothèque, poser et retirer un filtre. La fenêtre ne fige pas, et le bref « classement en cours » est acceptable.
