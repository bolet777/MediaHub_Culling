# Tasks: Règle unique de relecture

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1: Règles (US1, US3)

- [x] T001 Tests `RatingSyncRules` : les trois cas de conflit adoptent ; propriété « jamais `conflict` » ; jetons à vérifier gardent la note locale ; rouges
- [x] T002 `RatingSyncRules.reconcile` : `adopt` à la place de `conflict` ; verts
- [x] T003 Tests et code : `ExternalRatingRules.external` ignore l'annexe ; `sourcesContradict` retiré ; lecteurs sans note d'annexe

## Phase 2: Migration (US4)

- [x] T004 Test de migration : un accord « conflit » enregistré est rapproché (note du fichier adoptée)
- [x] T005 Migration `072-rating-conflicts-adopt`

## Phase 3: Écriture (US2)

- [x] T006 Tests modèle sur vrais JPEG : autre changement avant l'écriture (écrit, changement gardé), note changée après le clic (abandon silencieux, adoption), note changée avant le clic (écrit)
- [x] T007 `DirectFileTarget` (note et heure du clic), `DirectFileWriteExecution` (relecture, abandon, second essai), application (`superseded`)

## Phase 4: Retrait

- [x] T008 Phrase de conflit, différence, champs morts de `NoteCompactInput` ; clés orphelines
- [x] T009 Constitution 3.0.0

## Phase 5: Clôture

- [x] T010 Passe complète ; `verification.md`
- [x] T011 Contrôle manuel par l'auteur ([quickstart.md](quickstart.md), copies seulement)
- [x] T012 Après validation : README, rapport de synchronisation retiré de la constitution (gouvernance), commit local

## Dépendances

T001 → T002 → T003 ; T002 → T004 → T005 ; T002 → T006 → T007 → T008 → T009 → T010 → T011 → T012.
