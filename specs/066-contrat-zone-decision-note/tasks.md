---

description: "Tâches d'implémentation de la slice 066"
---

# Tasks: Stabiliser le contrat de la zone décision/note

**Input**: `/specs/066-contrat-zone-decision-note/`

**Tests**: obligatoires. Suites hébergées conservées ; builders testés purement.

## Phase 1: Setup — référence

- [X] T001 Exécuter le filtre de `quickstart.md` (sans `DecisionPanelStateTests`) et consigner dans `verification.md`

## Phase 2: User Story 2 — état explicite (P1)

- [X] T002 [P] [US2] Créer `Sources/MediaHubCulling/DecisionPanelState.swift` : `DecisionPanelState`, `DecisionPanelActions`, builders `single` et `group` selon `data-model.md`
- [X] T003 [P] [US2] Créer `Tests/MediaHubCullingTests/DecisionPanelStateTests.swift` : sans sélection, photo seule décidée ou non, ligne de note et présentation compacte, groupe uniforme, groupe mixte, groupe sans note, tout « à vérifier », couple seul avec décisions différentes, bilan de couple
- [X] T004 `swift build` + `DecisionPanelStateTests` ; consigner

## Phase 3: User Story 3 — vue réduite au rendu (P2)

- [X] T005 [US3] `DecisionCommandBar` : remplacer les propriétés d'entrée par `state` et `actions` ; retirer le code inaccessible (`storageLine`, `groupedBody`, `FileWriteRow`, `differenceCard`, `resolveMenu`, `clearButton`, `releaseButton`, leurs paramètres) et les clés de traduction devenues orphelines
- [X] T006 [US3] `DecisionPanel` : lire les faits dans `AppModel`, appeler `DecisionPanelState.single`, passer les actions actuelles ; retirer les calculs de présentation de la vue
- [X] T007 [US3] `GroupActionPanel` : appeler `DecisionPanelState.group` ; retirer `activeDecision`, `clearSelected` et les calculs de présentation de la vue

## Phase 4: User Story 1 — même zone (P1)

- [X] T008 [US1] Filtre de `quickstart.md` complet ; consigner
- [X] T009 Plafond de localisation de `DecisionPanelState.swift` ; `LocalizationLiteralCeilingTests`

## Phase 5: Clôture

- [X] T010 Vérifier SC-002 et l'absence d'accès élargi
- [X] T011 `swift build` puis `./Scripts/test.sh full` ; consigner
- [X] T012 Contrôle manuel de `quickstart.md` par l'auteur
- [X] T013 Après validation : README, plan d'audit, commit local unique

## Dépendances

T001 → T002/T003 → T004 → T005-T007 (même pas de compilation) → T008-T010 → T011 → T012 → T013.
