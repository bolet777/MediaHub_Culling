# Tasks: Couvrir les deux gardes des files d'écriture

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1: Tests (US1, US2)

- [x] T001 `PickWriteModelTests` : la décision suivante suit le fichier écrit par la file quand il n'a pas pu être observé
- [x] T002 `KeywordWriteActivationTests` : une photo en cours d'écriture n'est pas réécrite ni comptée par une seconde passe

## Phase 2: Clôture

- [x] T003 Trois exécutions, sabotages, passe complète, `verification.md`
- [x] T004 Contrôle par l'auteur ([quickstart.md](quickstart.md))
- [x] T005 Après validation : README, commit local

## Dépendances

T001, T002 → T003 → T004 → T005.
