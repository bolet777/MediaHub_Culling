# Tasks: Pas de XMP

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1: Tests (US1, US2)

- [x] T001 Tests : un `.xmp` voisin (valide, mal formé, ambigu) ne donne ni mot-clé, ni personne, ni avis, ni état « non lue » ; rouges
- [x] T002 Test : une photo lue avec un `.xmp` est relue une fois et perd ses valeurs `.xmp` ; les associations Culling restent ; rouge

## Phase 2: Lecture (US1, US2)

- [x] T003 Découverte sans relevé des `.xmp`
- [x] T004 Lecture de l'image seule ; rattachement retiré ; lecteur sans lecture de `.xmp`
- [x] T005 `photosNeedingKeywordRead` sans `.xmp` observés ; une ligne `src_sidecar` rend la photo à relire ; T001 et T002 verts

## Phase 3: Écriture (US3)

- [x] T006 `KeywordFileWrite` ne lit plus le `.xmp` voisin

## Phase 4: Règles et tests existants

- [x] T007 Constitution 3.1.0 ; `CLAUDE.md`
- [x] T008 Doubles, fixtures et tests de rattachement mis à jour ou retirés

## Phase 5: Clôture

- [x] T009 Passe complète ; `verification.md`
- [x] T010 Contrôle manuel par l'auteur ([quickstart.md](quickstart.md), copies seulement)
- [x] T011 Après validation : README, commit local

## Dépendances

T001, T002 → T003 → T004 → T005 → T006 → T007 → T008 → T009 → T010 → T011.
