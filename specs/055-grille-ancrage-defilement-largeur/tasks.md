# Tasks: Ancrage du défilement quand la largeur de la grille change

**Input**: [spec.md](spec.md), [plan.md](plan.md), [data-model.md](data-model.md), [contracts/scroll-anchor.md](contracts/scroll-anchor.md)

## Phase 1: Fondations

- [X] T001 Ajouter `GridScrollAnchor` et `GridScrollRestoration` (capture + `targetOriginY` borné) dans `Sources/MediaHubCulling/PhotoGrid.swift` selon `data-model.md`

## Phase 2: US1 — Inspecteur / clic (P1)

- [X] T002 [US1] Écrire TV-007 et TV-001 dans `Tests/MediaHubCullingTests/GridAnchorTests.swift` (600 photos, 1000→659 pt par `frame`, photo 250) ; exécuter et consigner l'échec dans `specs/055-grille-ancrage-defilement-largeur/verification.md`
- [X] T003 [US1] Brancher capture (`apply`, `reflectScrolledClipView`) et restauration dans `PhotoGridView.layout()` dans `Sources/MediaHubCulling/PhotoGrid.swift`
- [X] T004 [US1] Vérifier TV-001 et TV-007 verts (`swift test --filter GridAnchorTests`)

## Phase 3: US2 — Redimensionnements (P1)

- [X] T005 [US2] TV-002 (deux changements de colonnes) et TV-003 (principale hors écran, ancrage haut) dans `Tests/MediaHubCullingTests/GridAnchorTests.swift`

## Phase 4: US3 — Largeur stable (P1)

- [X] T006 [US3] TV-004 dans `Tests/MediaHubCullingTests/GridAnchorTests.swift` ; confirmer `GridScrollTests` inchangés

## Phase 5: US4 — Liste et bornes (P2)

- [X] T007 [US4] TV-005 et TV-006 (liste) dans `Tests/MediaHubCullingTests/GridAnchorTests.swift`

## Phase 6: Polish

- [X] T008 Rédiger `specs/055-grille-ancrage-defilement-largeur/verification.md` (résultats, essais manuels)
- [X] T009 [P] Phrase grille / ancrage défilement dans `docs/README.md` si la grille y est décrite
- [X] T010 Exécuter `./Scripts/test.sh fast` et noter le résultat dans `verification.md`
- [X] T011 Cocher toutes les tâches terminées dans ce fichier

## Dependencies

T001 → T002 → T003 → T004 → T005–T007 (parallélisables entre eux après T004) → T008–T011