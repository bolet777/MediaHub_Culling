---

description: "Tâches d'implémentation de la slice 063"
---

# Tasks: Isoler la portée et la projection de la bibliothèque

**Input**: documents de conception dans `/specs/063-isoler-projection-bibliotheque/`

**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/`, `quickstart.md`

**Tests**: obligatoires. Caractérisation « filtre + contenu + sélection » avant extraction. Tests purs du nouveau type. Assertions existantes conservées.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup — état de référence

- [X] T001 Exécuter le filtre de `quickstart.md` (sans `LibraryProjectionTests`) et consigner le résultat dans `specs/063-isoler-projection-bibliotheque/verification.md`

## Phase 2: Foundational — risque manquant

- [X] T002 Ajouter dans `Tests/MediaHubCullingTests/ContentSearchModelTests.swift` la caractérisation « filtre + contenu + sélection » décrite dans `research.md` §8 ; elle doit passer sur le code actuel
- [X] T003 Exécuter `ContentSearchModelTests` et consigner

**Checkpoint**: risque caractérisé, code applicatif inchangé.

## Phase 3: User Story 3 — un calcul séparé (P2, prérequis technique de US1/US2)

- [X] T004 [P] Créer `Sources/MediaHubCulling/LibraryProjection.swift` selon `contracts/projection.md` : `Input`, `Base`, `base`, `ranked`, `selection`
- [X] T005 [P] Créer `Tests/MediaHubCullingTests/LibraryProjectionTests.swift` : chaque portée, filtres dans la portée, compte avant couples, couples complets/partiels/séparés, sens descendant, `ranked` (ordre, identités absentes, tri de session, liste vide), `selection` (conservation, changement de vue, principale absente)
- [X] T006 `swift build` + `LibraryProjectionTests` ; consigner

## Phase 4: User Story 1 — même grille (P1)

- [X] T007 [US1] Dans `MediaHubCullingApp.swift`, faire construire par `recomputeDisplayedPhotos` un `LibraryProjection.Input` et utiliser `base` ; retirer le `switch` de portée, le filtrage, l'inversion et la construction des entrées
- [X] T008 [US1] Filtres `ScopeTransition*`, `SelectAllTests`, `FilterBarModelTests`, `StarKeepModelTests`, `CapturePair` ; consigner

## Phase 5: User Story 2 — sélection et classements (P1)

- [X] T009 [US2] Remplacer `publishedSelection` par `LibraryProjection.selection` dans `recomputeDisplayedPhotos` ; supprimer `publishedSelection`
- [X] T010 [US2] Dans `applyContentSearchRankingIfNeeded` (`MediaHubCullingApp.swift`), garder synchronisation, garde d'état et fenêtre ; déléguer le réordonnancement à `ranked` ; n'appliquer que si non vide
- [X] T011 [US2] Dans `applySimilarPhotoRankingIfNeeded` (`AppModel+SimilarPhotoSearch.swift`), garder génération, relance et cas sans candidat ; déléguer le réordonnancement à `ranked`
- [X] T012 [US2] Filtres `ContentSearchModelTests`, `ContentSearchGridTests`, `SimilarPhotoSearchModeTests`, `SelectionGridTests` ; consigner

## Phase 6: Polish & clôture

- [X] T013 Vérifier SC-004 : `recomputeDisplayedPhotos` ne contient plus de logique de portée, filtre, couple, ordre, réordonnancement ni remappage ; aucun accès privé élargi
- [X] T014 Plafond de localisation : inscrire `LibraryProjection.swift` à 0 dans `Tests/Support/localization-literal-ceiling.json` si requis ; filtre `LocalizationLiteralCeilingTests`
- [X] T015 `swift build` puis `./Scripts/test.sh full` ; consigner
- [X] T016 Contrôle manuel de `quickstart.md` par l'auteur ; consigner séparément
- [X] T017 Après validation : `specs/README.md`, `docs/README.md`, `Tests/README.md`, plan d'audit ; commit local unique de la slice

## Dépendances

T001 → T002 → T003 → T004/T005 → T006 → T007 → T008 → T009-T011 → T012 → T013-T015 → T016 → T017.
