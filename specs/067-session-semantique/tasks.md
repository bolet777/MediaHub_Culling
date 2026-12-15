---

description: "Tâches d'implémentation de la slice 067"
---

# Tasks: Extraire la session sémantique de l'application

**Input**: `/specs/067-session-semantique/`

**Tests**: obligatoires. Horloge factice d'abord ; suites sémantiques conservées ; tests de la session avec hôte factice.

## Phase 1: Setup — référence

- [x] T001 Exécuter le filtre de `quickstart.md` sur le code actuel et consigner dans `verification.md`

## Phase 2: Prérequis (US3)

- [x] T002 [US3] `Tests/Support/SemanticAnalysisTestDoubles.swift` : `FakeAutoStartClock` ne réveille que les échéances atteintes et ne touche plus l'heure au réveil
- [x] T003 Test instable 20 fois ; `SemanticAutoStart`, `SemanticPauseResume`, `SemanticTextEncoderLifecycle` ; consigner

## Phase 3: User Story 2 — session (P1)

- [x] T004 [US2] Créer `Sources/MediaHubCulling/SemanticSearchSession.swift` (session + `SemanticSessionHost`) selon `data-model.md`, logique reprise des quatre extensions
- [x] T005 [US2] Créer `Sources/MediaHubCulling/AppModel+SemanticSession.swift` : conformité à l'hôte, façade d'une ligne
- [x] T006 [US2] `MediaHubCullingApp.swift` : retirer les 28 propriétés, créer `semanticSession`, poser l'hôte, relayer, `applySemanticIndexingStatus` enregistre dans la session, `shutDown` appelle `semanticSession.shutDown()`
- [x] T007 [US2] Retirer `AppModel+Semantic{AutoStart,Pause,Throughput}.swift` ; réduire `AppModel+SemanticIndexing.swift` ; lecteurs (`ContentSearchStatePanel`, `AppModel+ContentSearchModel`, `AppModel+ContentSearchAnalysisPresentation`) sur la session
- [x] T008 Tests : accès aux crochets par `model.semanticSession` (aucune assertion changée)
- [x] T009 `swift build` + filtre ; consigner

## Phase 4: Tests de la session (US2)

- [x] T010 [US2] Créer `Tests/MediaHubCullingTests/SemanticSearchSessionTests.swift` : démarrage refusé (hôte inutilisable, bibliothèque non listée), pause prioritaire, décision système avec et sans run, reprise forcée levée au changement de raison, fin annulée (personne / système), démarrage automatique sans préconditions, arrêt complet
- [x] T011 `swift build` + filtre ; consigner

## Phase 5: Clôture

- [x] T012 Vérifier SC-002, SC-003, SC-006 (inventaire, fichiers, tailles)
- [x] T013 Plafonds de localisation ; `LocalizationLiteralCeilingTests`, `LocalizationCatalogTests` ; `./Scripts/test.sh full` ; consigner
- [x] T014 Contrôle manuel de `quickstart.md` par l'auteur
- [x] T015 Après validation : README, plan d'audit, commit local unique

## Dépendances

T001 → T002-T003 → T004-T005 → T006-T008 → T009 → T010-T011 → T012-T013 → T014 → T015.
