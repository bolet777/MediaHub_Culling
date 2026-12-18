# Tasks: Abaisser le seuil du reclassement immédiat (095)

- [x] T001 Banc étendu : sens du filtre séparés, filtre sans recherche, budget réglable (`MEDIAHUB_MEASURE_SEARCH_BUDGET`), coût du classement immédiat par nombre d'entrées.
- [x] T002 Diagnostic : les 400 ms viennent du classement immédiat ; plancher sans recherche de 42 à 62 ms ; choix de 250.
- [x] T003 Spec, avec l'objectif exprimé en écart au filtre sans recherche.
- [x] T004 Tests du budget par défaut : 300 entrées rouge sur 12 000 ; garde-fou à 200.
- [x] T005 `synchronousEntryBudget` = 250, avec la raison en commentaire.
- [x] T006 Passe complète verte.
- [x] T007 Mesure après : écart de +14 ms au plus.
- [x] T008 `verification.md`.
- [x] T009 Contrôle manuel (SC-004) par l'auteur, OK le 2026-12-18 ; commit.
