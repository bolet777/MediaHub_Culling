# Tasks: Retrait du stockage `.xmp`

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1: Migration (US2)

- [x] T001 `NoSidecarStorageMigrationTests` : catalogue d'avant 075 recréé ; après ouverture, valeurs `.xmp` retirées, photo à relire, autres photos et `cull_` identiques, colonnes absentes, clés étrangères valides ; rouge
- [x] T002 Migration `v22-no-sidecar-storage` ; vert

## Phase 2: Modèle et catalogue (US1)

- [x] T003 Retrait de `KeywordContainer`, `SidecarRecord`, avis, provenances et jeton annexe ; catalogue adapté
- [x] T004 Retrait de `KeywordWriteFailureKind.sidecarChanged` ; lecture tolérante des anciens codes

## Phase 3: Interface (US1)

- [x] T005 Cas et textes « sidecar » retirés (catalogue de traduction, plafond des littéraux)

## Phase 4: Tests existants

- [x] T006 Tests et fixtures adaptés

## Phase 5: Clôture

- [x] T007 SC-001 ; passe complète ; `verification.md`
- [x] T008 Contrôle manuel par l'auteur ([quickstart.md](quickstart.md))
- [x] T009 Après validation : README, commit local

## Dépendances

T001 → T002 → T003 → T004 → T005 → T006 → T007 → T008 → T009.
