# Tasks: Extraire le classement de la recherche par contenu (094)

## Phase 1 — Caractérisation (faite le 2026-12-18)

- [x] T001 `ContentSearchRankingCharacterizationTests` : 7 tests, sur le code d'avant.
  - sous le budget, corpus en cache : synchrone, sans « recherche en cours » ;
  - au-dessus du budget : asynchrone ;
  - au budget exact : synchrone (budget inclusif) ;
  - corpus oublié : asynchrone même sous le budget ;
  - mêmes entrées : aucun reclassement, aucune publication ;
  - « 200 de plus » au-delà des entrées classées : asynchrone, limite de parcours 400, fenêtre gardée à 400 ;
  - « 200 de plus » dans les entrées classées : grille élargie tout de suite ; puis tout visible : rien.
- [x] T002 Sabotages, chacun détecté puis retiré :
  - budget `>=` au lieu de `>` : 1 test échoue ;
  - chemin synchrone supprimé : 2 tests ;
  - saut « mêmes entrées » supprimé : 4 tests ;
  - « 200 de plus » toujours asynchrone : 1 test ;
  - présentation non gardée : 1 test.
- [x] T004 Test d'équivalence immédiat / tâche de fond, vert sur le code d'avant ; sabotage (vecteur inversé) détecté.
- [x] T005 Banc `ContentSearchRankingMeasureTests` (fenêtre affichée) et mesure « avant », 2 passes.
- [x] T003 Stabilité : 3 passes de la caractérisation, de `ContentSearchExplorationBehaviorTests` et de `ContentSearchModelTests` (17 tests), 0 échec.

## Phase 2 — Extraction (feu vert le 2026-12-18)

- [x] T010 `ContentSearchRanking.swift` : décision pure `.none / .synchronous / .asynchronous` (FR-001), tests directs sans `AppModel`.
- [x] T011 Préparation commune aux deux calculs (FR-002).
- [x] T012 Disponibilité calculée une fois (FR-003) ; `validateContentSearch`, `showMoreContentSearchResults` et le reclassement l'utilisent.
- [x] T013 Budget et entrées classées quittent `AppModel` (FR-004). `ContentSearchExplorationBehaviorTests` (2 endroits) et la caractérisation abaissent le budget par le nouveau type : seul changement permis dans les tests.
- [x] T014 Façades d'une ligne dans `AppModel` (FR-005) ; plafond de littéraux pour le nouveau fichier.
- [x] T015 Caractérisation verte sans changer d'assertion ; `./Scripts/test.sh full` vert ; lignes : −125 dans `AppModel.swift`, SC-002 (−150) non atteint, voir vérification.
- [x] T017 Mesure « après » : 3 passes, dont une intercalée avec une passe « avant » ; pas plus lent.
- [x] T016a `verification.md`.
- [x] T016b Contrôle manuel (SC-004) par l'auteur, OK le 2026-12-18 ; commit.
