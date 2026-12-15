---

description: "Tâches d'implémentation de la slice 068"
---

# Tasks: Séparer le stockage interne de `SemanticIndex`

**Input**: `/specs/068-stockage-index-semantique/`

**Tests**: obligatoires. Test déterministe de concurrence d'abord ; suites de l'index conservées.

## Phase 1: Setup — référence

- [x] T001 Exécuter le filtre de `quickstart.md` et relever l'inventaire public ; consigner dans `verification.md`

## Phase 2: Concurrence (US3)

- [x] T002 [US3] `SemanticIndexPathCoordination` : crochet `testingAfterInitialDatabasePoolOpen` ; appel dans `SemanticIndex.init` pendant la création initiale
- [x] T003 [US3] `SemanticIndexFileMutationTests` : test déterministe (première ouverture retenue après création du fichier, seconde ouverture concurrente) ; constater l'échec sur le code actuel
- [x] T004 [US3] `awaitInitialFileBootstrap` + ordre de `withExclusiveInitialFileBootstrap` ; test vert ; filtre ; consigner

## Phase 3: User Story 2 — découpage (P1)

- [x] T005 [US2] `SemanticIndexSchema.swift` ; `SemanticIndex` délègue
- [x] T006 [US2] `SemanticIndexStore.swift` ; opérations et protocole de commit délèguent le SQL
- [x] T007 [US2] `SemanticIndexLifecycle.swift` ; méthodes statiques publiques relayées
- [x] T008 [US2] `SemanticIndex+Storage.swift`, `SemanticIndex+Encoding.swift`
- [x] T009 `swift build` + filtre + inventaire public ; consigner

## Phase 4: Clôture

- [x] T010 Vérifier SC-002, SC-003 (inventaire, tailles) et l'absence de `pool.write`/`pool.read` dans le store
- [x] T011 Test de concurrence 30 fois ; `./Scripts/test.sh full` ; consigner
- [x] T012 Revue par l'auteur ; contrôle manuel (analyse + recherche par contenu, `--isolated`) réussi
- [x] T013 Après validation : README, plan d'audit, deux commits locaux (correctif de concurrence puis découpage)

## Dépendances

T001 → T002-T004 → T005 → T006 → T007 → T008-T009 → T010-T011 → T012 → T013.
