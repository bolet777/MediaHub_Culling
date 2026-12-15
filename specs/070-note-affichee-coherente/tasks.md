# Tasks: Une note affichée cohérente

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [contracts/note-affichee.md](contracts/note-affichee.md)

## Phase 1: Référence

- [x] T001 Filtre de `quickstart.md` sur le code actuel ; consigner

## Phase 2: User Story 1 — couple (P1)

- [x] T002 [US1] Tests `DecisionPanelStateTests` : couple JPEG 2 / DNG 0, JPEG à vérifier, DNG seul noté, notes égales, groupe inchangé ; rouges
- [x] T003 [US1] `DecisionPanelState.group` : note de l'identité, phrase de différence ; clés fr/en ; verts

## Phase 3: User Story 2 — instantané (P1)

- [x] T004 [US2] `CatalogNoteSourcesTests` : instantané initial, cohérence après écriture vérifiée, une publication par transaction
- [x] T005 [US2] `Catalog.observeNoteSources` ; `AppModel` passe de cinq abonnements à un

## Phase 4: User Story 3 — écriture active (P2)

- [x] T006 [US3] Tests `NoteCompactStatusTests` (écriture active avant différence et conflit, à vérifier avant écriture, actions masquées) ; rouges
- [x] T007 [US3] `NoteCompactPresentation` : priorité et actions ; verts
- [x] T008 [US3] `NoteDisplayFlowTests` (modèle) : écriture retenue avant remplacement, ligne jamais « Notes différentes », puis « Écrite » ; couple : inspecteur = vignette

## Phase 5: Clôture

- [x] T009 Suites du quickstart ; tests mis à jour listés ; localisation
- [x] T010 Passe complète ; consigner
- [x] T011 Contrôle manuel par l'auteur (quickstart, copies seulement)
- [x] T012 Après validation : README, deux commits locaux (lecture combinée, puis couple et ligne d'écriture)

## Dépendances

T001 → T002 → T003 ; T004 → T005 ; T006 → T007 → T008 ; tout → T009 → T010 → T011 → T012.
