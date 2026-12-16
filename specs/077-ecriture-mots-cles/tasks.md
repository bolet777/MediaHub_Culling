# Tasks: Écriture des mots-clés hors d'`AppModel`

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1: Caractérisation

- [x] T001 `KeywordWriteActivationTests` : trois ajouts rapides, dont un répété ; chaque mot-clé écrit une fois, l'autre photo intacte ; verte sur le code d'avant

## Phase 2: Coordinateur (US1, US2)

- [x] T002 `KeywordWriteCoordinator` : couples en cours, écriture d'un mot-clé, reprise des associations en attente ; plafond des littéraux
- [x] T003 `AppModel` délègue ; `scheduleKeywordFileWrite`, `resumePendingKeywordWrites`, `keywordWritesInFlight` retirés

## Phase 3: Clôture

- [x] T004 Tests ciblés, sabotages, passe complète, mesures, `verification.md`
- [x] T005 Contrôle manuel par l'auteur ([quickstart.md](quickstart.md))
- [x] T006 Après validation : README, commit local

## Dépendances

T001 → T002 → T003 → T004 → T005 → T006.
