# Vérification — slice 067

Base : `24a1064` (correctif d'en-tête hors slice ; passe complète : 2 383 réussis, 81 ignorés, 0 échec).

## T001 — ligne de base (code actuel)

Filtre de `quickstart.md` (sans `SemanticSearchSession`, pas encore écrit) : 114 tests (90 + 24), 2 ignorés, 0 échec.

## T002-T003 — horloge factice (prérequis)

Cause : `advance` réveillait toutes les attentes, et l'attente réveillée avançait l'heure jusqu'à sa propre échéance. Si `sleep(until: t+45)` s'inscrivait avant `advance(10)`, l'heure sautait à 45 puis 85 (au lieu de 50).

Correctif : paires (échéance, continuation) ; `advance` ne réveille que les échéances atteintes ; le réveil ne touche plus l'heure.

- `testFakeAutoStartClockAdvances` : 20/20 réussis.
- `SemanticAutoStart`, `SemanticPauseResume`, `SemanticTextEncoderLifecycle`, `SemanticAnalysisTestDoubles` : 16 tests, 0 échec.

Conséquence dans la session : l'échéance du démarrage automatique et de la reprise système est fixée avant de lancer la tâche (`fireDate`, déjà calculé pour le compte à rebours), plus au premier tour de la tâche. Sans effet visible (microsecondes) ; rend le délai indépendant du moment où la tâche démarre.

## T004-T009 — session et délégation

- `SemanticSearchSession` possède les 28 propriétés de research §1 ; `AppModel` garde `semanticSession`, un relais `objectWillChange` et une façade d'une ligne (`AppModel+SemanticSession.swift`).
- `AppModel.applySemanticIndexingStatus` → `semanticSession.publish` → `semanticSessionDidRecord` (effets d'affichage inchangés : message de démarrage refusé, corpus, panneau limité à 2 rafraîchissements/s).
- Appels internes d'`AppModel` directement sur la session (surveillance, changement et retrait de bibliothèque, fin de découverte et de lecture des mots-clés, arrêt).
- Tests : 7 fichiers, chemins des crochets seulement (`model.semanticSession.…`), aucune assertion changée.

Filtre : 114 tests (90 + 24), 2 ignorés, 0 échec — identique à T001.

## T010-T011 — tests de la session

`SemanticSearchSessionTests` (15 tests, hôte factice sauf un) : démarrage sans catalogue, état et instantané publiés, annulation et préparation du modèle, pause mémorisée prioritaire sur reprise système, reprise forcée et démarrage automatique, reprise après pause, démarrage explicite qui lève la pause, confirmation de reprise forcée, décision système sans run, reprise forcée levée au changement de raison, lecture des conditions surveillées, démarrage automatique sans catalogue, annulation par la personne, arrêt sans tâche restante, arrêt d'`AppModel` qui arrête la session, hôte non retenu.

Les rappels périmés restent couverts par `AppModelSemanticIndexingTests.testStaleCallbacksIgnoredAfterLibraryChange` et `SemanticBackgroundRobustnessTests` (vrai run).

Filtre + `SemanticSearchSession` + localisation : 125 + 26 tests, 2 ignorés, 0 échec.

## T012 — critères

- SC-002 : aucune des 28 propriétés n'est déclarée dans `AppModel` (recherche par nom dans `Sources/` : seules la session et ses lecteurs les citent).
- SC-003 : `AppModel+Semantic{AutoStart,Pause,Throughput}.swift` retirés ; `AppModel+SemanticIndexing.swift` passe de 288 à 99 lignes (lecture servie, effacement, changement d'espace, récupération).
- SC-006 : `MediaHubCullingApp.swift` 5 652 → 5 627 lignes. Nouveaux fichiers : `SemanticSearchSession.swift` 488, `SemanticSessionMeters.swift` 85, `AppModel+SemanticSession.swift` 77, `SemanticSearchSession+Policy.swift` 44, `SemanticSessionHost.swift` 40. Une première version d'un seul fichier faisait 623 lignes : débit, compte à rebours, protocole et politique en sont sortis.
- FR-006 : `shutDown()` annule désormais aussi la surveillance système, le compte à rebours, la reprise automatique et le débit (avant : seulement le run).

## T013 — clôture automatique

Plafonds de localisation : 5 fichiers ajoutés, 3 retirés (0 chacun). Passe complète (`./Scripts/test.sh full`) : **2 398 réussis, 81 ignorés, 0 échec**.

## T014 — contrôle manuel

Contrôle manuel de `quickstart.md` réussi (2026-12-15) : analyse, pause, reprise, changement de bibliothèque, recherche par contenu, fermeture pendant une analyse.

## T015 — clôture

README, plan d'audit et commit local.
