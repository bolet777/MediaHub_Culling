---

description: "Tâches d'implémentation de la slice 064"
---

# Tasks: Réduire le contrat et le couplage de la grille de photos

**Input**: `/specs/064-contrat-grille-photos/`

**Tests**: obligatoires. Caractérisations hébergées avant le refactor ; suites de grille conservées.

## Phase 1: Setup — référence

- [X] T001 Exécuter le filtre de `quickstart.md` sur le code actuel et consigner dans `verification.md`

## Phase 2: Caractérisations (US1, avant refactor)

- [X] T002 [US1] Créer `Tests/MediaHubCullingTests/GridHostedUpdateTests.swift` : `PhotoGrid` dans `NSHostingView` ; chemin « rien » (décision et note changées : aucune cellule reconfigurée, pastille et bande à jour) ; chemin « cellules » (ajout : cellules gardées, sélection multiple et principale) ; chemin « rechargement » (inversion : sélection et principale reposées) ; mode liste + données + ancre en un passage ; menu « Semblables » en liste après changement de largeur
- [X] T003 Exécuter `GridHostedUpdateTests` sur le code actuel ; consigner

## Phase 3: Découpage (prépare US3)

- [X] T004 [US3] Déplacer sans changement : `GridMetrics`/`GridMove` → `GridMetrics.swift` ; `GridScrollAnchor`/`GridScrollRestoration` → `GridScrollKeeper.swift` ; `GridCollectionView` → `GridCollectionView.swift` ; cellules → `PhotoGridCells.swift` ; vues de cellule → `PhotoGridCellViews.swift` ; `PhotoGridView` → `PhotoGridView.swift` (fait après T014 pour SC-003) ; plafonds de localisation
- [X] T005 `swift build` + filtre `quickstart.md` ; consigner

## Phase 4: User Story 2 — snapshot (P1)

- [X] T006 [P] [US2] Créer `PhotoGridSnapshot.swift` ; `PhotoGridView.apply(_:)` par étapes nommées ; `PhotoGrid.snapshot` ; retrait de l'ancien `apply`
- [X] T007 [P] [US2] Créer `Tests/MediaHubCullingTests/PhotoGridTestSupport.swift` (extension `apply(photos:…)` qui construit le snapshot) et `PhotoGridSnapshotTests.swift`
- [X] T008 `swift build` + filtre ; consigner

## Phase 5: User Story 3 — composants (P2)

- [X] T009 [US3] `GridScrollKeeper` + `GridScrollHost` ; la grille délègue l'état d'ancre ; `GridScrollKeeperTests`
- [X] T010 `swift build` + `Grid` ; consigner
- [X] T011 [US3] `GridIntent` + `GridInteractionOwner` ; `GridCollectionView` sans fermetures d'action ; ajuster les 7 appels directs (`StarGridTests`, `GridAnchorHostedTests`, `LibraryListTests`)
- [X] T012 `swift build` + filtre ; consigner
- [X] T013 [US3] `GridCellContent` ; `PhotoItem` et `PhotoListItem` le composent, différences de research §4 conservées
- [X] T014 `swift build` + filtre ; consigner

## Phase 6: Clôture

- [X] T015 Vérifier SC-002, SC-003 et l'absence de lecture d'`AppModel` dans les composants extraits
- [X] T016 `LocalizationLiteralCeilingTests`, `LocalizationCatalogTests` ; `swift build` puis `./Scripts/test.sh full` ; consigner
- [X] T017 Contrôle manuel de `quickstart.md` par l'auteur
- [X] T018 Après validation : README, plan d'audit, commit local unique

## Dépendances

T001 → T002-T003 → T004-T005 → T006/T007 → T008 → T009-T010 → T011-T012 → T013-T014 → T015-T016 → T017 → T018.
