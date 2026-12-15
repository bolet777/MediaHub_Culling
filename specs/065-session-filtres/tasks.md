---

description: "Tâches d'implémentation de la slice 065"
---

# Tasks: Donner une frontière à la session de filtres

**Input**: `/specs/065-session-filtres/`

**Tests**: obligatoires. Parcours bout en bout avant le refactor ; suites de filtres conservées.

## Phase 1: Setup — référence

- [x] T001 Exécuter le filtre de `quickstart.md` sur le code actuel et consigner dans `verification.md`

## Phase 2: Caractérisation (US1, avant refactor)

- [x] T002 [US1] Créer `Tests/MediaHubCullingTests/FilterSessionFlowTests.swift` : recherche par contenu triée par proximité, panneau ouvert, brouillon appliqué (proximité conservée, préférence non écrite, pastilles), pastille retirée panneau ouvert (fin de session, focus grille), feuille annulée (panneau et brouillon revenus, jeton), vue agrandie (tenue puis révélation)
- [x] T003 Exécuter `FilterSessionFlowTests` sur le code actuel ; consigner

## Phase 3: User Story 2 — sous-modèle (P1)

- [x] T004 [P] [US2] Créer `Sources/MediaHubCulling/FilterPanelModel.swift` selon `data-model.md`
- [x] T005 [P] [US2] Créer `Tests/MediaHubCullingTests/FilterPanelModelTests.swift` : ouverture, édition ouverte seulement, abandon et jeton du bouton, fin, application, tenue et révélation, dialogue (trois issues), feuille fermée, échecs
- [x] T006 [US2] `AppModel` : héberger `filterPanelModel`, relayer ses changements, déléguer la session ; façade inchangée ; `didSet` de `collectionDraft` → `collectionSheetClosed()`
- [x] T007 `swift build` + filtre ; consigner
- [x] T008 [US2] `FilterPanelOverlay`, `FilterPanelView`, `FiltersButton` lisent l'état de session dans le sous-modèle ; plafonds de localisation
- [x] T009 `swift build` + filtre ; consigner

## Phase 4: User Story 3 — en-tête (P2)

- [x] T010 [P] [US3] Créer `FilterHeaderPresentation.swift` (`SortMenuPresentation`, `ContentSearchHeaderText`) et `AppModel+FilterHeader.swift` (façade) ; retirer l'extension de `FilterBar.swift`
- [x] T011 [P] [US3] Créer `Tests/MediaHubCullingTests/FilterHeaderPresentationTests.swift`
- [x] T012 `swift build` + filtre ; consigner

## Phase 5: Clôture

- [x] T013 Vérifier SC-002, SC-003 et l'absence de lecture d'`AppModel` dans le sous-modèle
- [x] T014 `LocalizationLiteralCeilingTests`, `LocalizationCatalogTests` ; `swift build` puis `./Scripts/test.sh full` ; consigner
- [x] T015 Contrôle manuel de `quickstart.md` par l'auteur
- [x] T016 Après validation : README, plan d'audit, commit local unique

## Dépendances

T001 → T002-T003 → T004/T005 → T006-T007 → T008-T009 → T010/T011 → T012 → T013-T014 → T015 → T016.
