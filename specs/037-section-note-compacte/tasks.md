---
description: "Tâches de la section Note compacte (inspecteur)"
---

# Tasks: Section Note compacte

**Statut implémentation** : 2026-12-07 — tâches réalisées ; voir [verification.md](verification.md).

## Phase 1: Setup

- [x] T001 Index `specs/README.md` ligne 037

## Phase 2: Foundational

- [x] T002 `NoteCompactStatusTests.swift`
- [x] T003 `NoteCompactStarTests.swift`
- [x] T004 `NoteCompactPresentation.swift`
- [x] T005 `StarClick.swift` + `PhotoGrid.swift`

## Phase 3: US1

- [x] T006 `NoteCompactLayoutTests` (fraction)
- [x] T007 `DecisionCommandBar` compact + `ThumbnailStarClick`
- [x] T008 Câblage `DecisionPanel` + `AppModel.noteCompactInput`

## Phase 4: US2

- [x] T009 Tests mapper S7/S8/S10
- [x] T010 Statut compact, fin carte cuivre
- [x] T011 Conflit dans ligne statut (plus sous panneau)

## Phase 5: US3

- [x] T012 `NoteCompactMenuTests.swift`
- [x] T013 Menu « Options de la note »
- [x] T014 Résolution A7/A8 dans menu

## Phase 6: US4

- [x] T015 Layout menu 28 pt
- [x] T016 Popover ⓘ
- [x] T017 Libellés étoiles retrait sur 1

## Phase 7: US5

- [x] T018 Groupe : pas d’écriture fichier (inchangé)
- [x] T019 `NoteCompactSnapshotTests` + captures
- [x] T020 `verification.md`, `analysis.md`

## Phase 8: Polish

- [x] T021 Fraction UI retirée (helper `fraction` conservé pour tests texte)
- [x] T022 `swift build` + `swift test` complets verts