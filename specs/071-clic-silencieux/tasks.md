# Tasks: Clic silencieux

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1: Présentation (US1, US2, US3)

- [x] T001 Tests `NoteCompactStatusTests` : écriture en file / en cours / vérifiée / fichier changé / relecture différente / annexe / différence / conflit → `note` neutre ; cinq cas à vérifier → `fileNoteToCheck` ; échec → `writeFailed` ; format refusé → neutre cadenas ; rouges (compilation : statuts absents)
- [x] T002 `NoteCompactPresentation` : 5 statuts, 2 actions ; clé fr/en ; verts
- [x] T003 Tests existants de menu et de statut (`NoteCompactMenuTests`, `InspectorNoteStatusTests`, `InspectorNoteMenuTests`, `InspectorNoteGroupTests`, `InspectorModelsTests`) mis à jour ; liste consignée dans `verification.md`

## Phase 2: Modèle (US1, US3, US4)

- [x] T004 `performNoteMenuAction`, `GroupActionPanel`, `DecisionPanelState.group` : `clearNote`, `retryWrite`
- [x] T005 Format non écrit au clic : pas d'annonce
- [x] T006 Bilan de groupe : échecs et absents seulement ; bilan de couple : échec du JPEG seulement
- [x] T007 Test modèle : note posée, écriture retenue puis vérifiée, la ligne ne change pas (remplace le test 070 « Écriture en cours ») ; tests de bilan

## Phase 3: Clôture

- [x] T008 Passe complète ; consigner dans `verification.md`
- [x] T009 Contrôle manuel par l'auteur ([quickstart.md](quickstart.md), copies seulement)
- [x] T010 Après validation : README, commit local

## Dépendances

T001 → T002 → T003 ; T002 → T004 → T005 → T006 → T007 ; tout → T008 → T009 → T010.
