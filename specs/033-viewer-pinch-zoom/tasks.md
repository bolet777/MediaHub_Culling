---
description: "Tâches pour le zoom par pincement dans la vue agrandie"
---

# Tasks: Zoom par pincement dans la vue agrandie

**Input**: Design documents from `/specs/033-viewer-pinch-zoom/`

**Prerequisites**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/gestes-zoom.md](contracts/gestes-zoom.md), [quickstart.md](quickstart.md)

**Tests**: demandés par la spécification (SC-003). Écrire les tests qui échouent avant le code correspondant.

**Organization**: US1 = pincement ; US2 = ⌘ + défilement ; US3 = non-régression et limites.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichiers différents, pas de dépendance vers une tâche inachevée de la même phase
- **[Story]**: US1…US3 dans les phases histoires

## Path Conventions

`Sources/CullingMedia/`, `Sources/MediaHubCulling/`, `Tests/CullingMediaTests/`, `Tests/MediaHubCullingTests/`. Ne pas modifier `Scripts/run-app.sh` ni `Scripts/install-app.sh`.

## Phase 1: Setup

**Purpose**: Ancrer le périmètre avant le code.

- [x] T001 Relire `Sources/MediaHubCulling/ViewerCanvas.swift` (`scrollWheel`, `doubleClick`, pan) et `Sources/MediaHubCulling/ViewerController.swift` (`toggleActual`, `level`, `plan`) ; noter dans un paragraphe court en tête de [research.md](research.md) si un écart avec ce plan apparaît au moment de l’implémentation (sans changer le comportement dans T001).

---

## Phase 2: Foundational (géométrie)

**Purpose**: Invariants IZ1–IZ5 testables sans AppKit.

**⚠️ CRITICAL**: aucune histoire utilisateur avant la fin de cette phase.

- [x] T002 [P] Étendre `Tests/CullingMediaTests/ViewerGeometryTests.swift` : `zoomAfterDelta` (ou équivalent) respecte `fitZoom…1.0` ; `originPreservingAnchor` garde le point image sous l’ancre sur cas fixes (coin, centre) et entrées aléatoires (graine fixe) — citer [data-model.md](data-model.md) IZ1.
- [x] T003 Implémenter les fonctions de [data-model.md](data-model.md) dans `Sources/CullingMedia/ViewerGeometry.swift` jusqu’à faire passer T002.

**Checkpoint**: géométrie verte.

---

## Phase 3: User Story 1 — Pincement trackpad (Priority: P1) 🎯 MVP

**Goal**: Zoom continu par `magnify`, ancrage au centre du geste.

**Independent Test**: simulation de deltas magnification sur le contrôleur ou tests d’intégration canvas ; quickstart §1.

- [x] T004 [P] [US1] Étendre `Tests/MediaHubCullingTests/ViewerControllerTests.swift` : suite de deltas positifs/négatifs bornés ; franchissement vers `isActualRequested` / chargement full aligné sur Z ; photo suivante remet le zoom ajusté (IZ3).
- [x] T005 [US1] Ajouter `displayZoom` et API `applyMagnification(anchor:delta:)` (ou nom équivalent) dans `Sources/MediaHubCulling/ViewerController.swift` ; faire passer T004.
- [x] T006 [P] [US1] Étendre `Tests/MediaHubCullingTests/ViewerLayoutTests.swift` ou tests canvas dédiés : à `displayZoom` intermédiaire, taille en points = `displaySizeInPoints` ; libellé barre conforme à [contracts/gestes-zoom.md](contracts/gestes-zoom.md).
- [x] T007 [US1] Implémenter `magnify(with:)` et le dessin à `displayZoom` dans `Sources/MediaHubCulling/ViewerCanvas.swift` ; brancher le contrôleur depuis `Sources/MediaHubCulling/PhotoViewer.swift` si nécessaire ; faire passer T006.

---

## Phase 4: User Story 2 — ⌘ + défilement (Priority: P1)

**Goal**: Zoom à la souris sans casser le pan sans ⌘.

**Independent Test**: quickstart §2 ; test simulant `scrollWheel` avec et sans `.command`.

- [x] T008 [P] [US2] Tests dans `Tests/MediaHubCullingTests/ViewerLayoutTests.swift` (ou fichier voisin) : `scrollWheel` sans ⌘ ne change pas `displayZoom` ; avec ⌘, `displayZoom` évolue et ancrage curseur sur cas fixe — [contracts/gestes-zoom.md](contracts/gestes-zoom.md).
- [x] T009 [US2] Modifier `scrollWheel(with:)` dans `Sources/MediaHubCulling/ViewerCanvas.swift` : si `event.modifierFlags.contains(.command)` et photo affichable, appliquer zoom via le contrôleur ; sinon conserver le pan actuel ; faire passer T008.

---

## Phase 5: User Story 3 — Raccourcis, refus, libellés (Priority: P2)

**Goal**: Z, double-clic, états illisibles, refus taille/budget, FR-006–FR-009.

**Independent Test**: quickstart §3 ; tests contrôleur existants toujours verts.

- [x] T010 [P] [US3] Étendre `Tests/MediaHubCullingTests/ViewerControllerTests.swift` et/ou `ViewerShortcutTests` : Z et double-clic inchangés par rapport à 009 ; illisible / indisponible ignore magnification ; refus `tooLarge` / budget identique à Z — citer messages `ViewerText` existants.
- [x] T011 [US3] Ajuster `Sources/MediaHubCulling/ViewerText.swift` et dérivés `level` dans `ViewerController.swift` pour pourcentages intermédiaires (règle `percent` 009) ; synchroniser toggle Z avec reset de `displayZoom` à ajusté ; faire passer T010.
- [x] T012 [US3] Vérifier `canPan` pour zoom intermédiaire (`data-model.md`) dans `ViewerCanvas.swift` : pan scroll, glisser et Maj + flèches cohérents.

---

## Phase 6: Polish & clôture

**Purpose**: Documentation de vérification et passe finale.

- [x] T013a [P] Rédiger `specs/033-viewer-pinch-zoom/verification.md` (tests automatisés, réserves matérielles, limites 009).
- [x] T013b [P] Exécuter [quickstart.md](quickstart.md) à la main — **réussi** le 2026-12-06 (retour utilisateur global ; Magic Mouse non rapportée).
- [x] T014 Lancer les filtres ciblés `ViewerGeometryTests`, `ViewerControllerTests`, `ViewerLayoutTests`, `ViewerShortcutTests`, puis `swift build` et **une** passe `swift test` complète ; rapporter comptes d’échecs/skips réels. Ne pas committer ni installer dans `/Applications`.

---

## Dependencies & order

```text
T001 → T002 → T003 → T004 → T005 → T006/T007 (T006 en parallèle après T005)
T003 → T008 → T009
T005 → T010 → T011 → T012 → T013a/T013b → T014
```

| Story | Dépend de |
|---|---|
| US1 (P1) | Phase 2 |
| US2 (P1) | Phase 2, US1 recommandé (contrôleur `displayZoom`) |
| US3 (P2) | US1 + US2 |

## Parallel example

Après T003 : T004 et T008 en parallèle (fichiers de tests différents). Après T005 : T006 et T008.

## Implementation strategy

1. Livrer **MVP** = Phase 2 + US1 (pincement seul utilisable).
2. Ajouter US2 (souris).
3. US3 + clôture.