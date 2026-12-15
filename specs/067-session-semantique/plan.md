# Implementation Plan: Extraire la session sémantique de l'application

**Branch**: `067-session-semantique` (répertoire documentaire ; branche git `main`) | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

Créer `SemanticSearchSession` (`@MainActor`, `ObservableObject`) qui reprend l'état et la logique de `AppModel+Semantic{AutoStart,Pause,Throughput}.swift` et la partie « run » de `AppModel+SemanticIndexing.swift`. Elle lit son contexte et applique ses effets par `SemanticSessionHost`, implémenté par `AppModel`. `AppModel` garde une façade d'une ligne par méthode, relaie les changements et appelle `shutDown()` de la session à l'arrêt. Prérequis : rendre `FakeAutoStartClock` déterministe.

## Technical Context

**Language/Version**: Swift 5, macOS 14+

**Primary Dependencies**: Combine (relais), `CullingMedia` (`SemanticIndexingCoordinator`, politiques, `SystemConditionMonitoring`, `SemanticThroughputTracker`), `CullingCore`.

**Storage**: aucun changement (`SemanticAnalysisPolicy` dans les mêmes préférences).

**Testing**: XCTest. Suites existantes : `AppModelSemanticIndexingTests`, `SemanticAutoStartTests`, `SemanticPauseResumeTests`, `SemanticBackgroundRobustnessTests`, `ContentSearchCorpusCacheTests`, `ContentSearchRefreshTests`, `ContentSearchNoWriteTests`, `ContentSearchAnalysis*`, `IndexingResponsivenessTests`, `ContentSearchExploration*`, `ContentSearchModel*`, `ContentSearchHeaderLayoutTests`, `ContentSearchStatusLine*`, `SemanticAnalysisTestDoublesTests`, `SemanticModel*`. Nouveau : `SemanticSearchSessionTests` (hôte factice).

**Stratégie de tests** (principe VI) : ligne de base ; horloge corrigée et test instable répété 20 fois ; suites ciblées après chaque étape ; une passe complète à la clôture.

**Constraints**: aucun changement visible ; aucun texte nouveau ; index, coordinateur et classement intacts ; aucun accès réseau.

**Scale/Scope**: 5 fichiers source nouveaux (session en 4 fichiers sous 500 lignes, `AppModel+SemanticSession.swift`), 3 retirés (`AppModel+Semantic{AutoStart,Pause,Throughput}.swift`), `AppModel+SemanticIndexing.swift` réduit, `MediaHubCullingApp.swift`, 3 lecteurs (`ContentSearchStatePanel`, `AppModel+ContentSearchModel`, `AppModel+ContentSearchAnalysisPresentation`), `Tests/Support/SemanticAnalysisTestDoubles.swift`, accès des tests aux crochets.

## Constitution Check

- **I.** Analyse identique après chaque étape.
- **II.** Aucune vue touchée hors lecture d'une façade.
- **III.** Aucune écriture de fichier ni de photo ; aucun accès réseau.
- **IV.** `ai_` inchangé ; aucune donnée mélangée.
- **V.** Le travail lourd reste dans le coordinateur, hors fil principal ; la session est `@MainActor` et ne fait que planifier et annuler. L'arrêt devient complet.
- **VI.** Horloge factice déterministe ; suites conservées ; tests de la session ; une passe complète.
- **VII.** Aucun texte nouveau.
- **VIII.** Une responsabilité sort d'`AppModel` (run d'analyse) ; fichiers sous 500 lignes.

**Gate** : PASS.

## Project Structure

```text
Sources/MediaHubCulling/
├── SemanticSearchSession.swift           (nouveau : état, run, démarrage auto, pause, conditions système, arrêt)
├── SemanticSearchSession+Policy.swift    (nouveau : politique d'analyse, services)
├── SemanticSessionHost.swift             (nouveau : protocole d'hôte)
├── SemanticSessionMeters.swift           (nouveau : débit, compte à rebours)
├── AppModel+SemanticSession.swift        (nouveau : hôte + façade d'une ligne)
├── AppModel+SemanticIndexing.swift       (réduit : lecture servie, effacement, espace, récupération)
├── AppModel+SemanticAutoStart.swift      (retiré)
├── AppModel+SemanticPause.swift          (retiré)
├── AppModel+SemanticThroughput.swift     (retiré)
└── MediaHubCullingApp.swift

Tests/
├── Support/SemanticAnalysisTestDoubles.swift   (horloge factice)
└── MediaHubCullingTests/SemanticSearchSessionTests.swift (nouveau)
```

## Design et séquencement

1. Ligne de base des suites ciblées.
2. Horloge factice : échéances, aucun saut ; test instable 20 fois ; suites qui l'utilisent.
3. `SemanticSearchSession` + `SemanticSessionHost` : logique reprise telle quelle, noms raccourcis.
4. `AppModel` : propriétés retirées, `semanticSession` créé à l'init, hôte posé, relais, façade, `shutDown`. Lecteurs mis à jour. Anciennes extensions retirées. Tests : accès aux crochets par `model.semanticSession`.
5. `SemanticSearchSessionTests` avec hôte factice : gardes de démarrage, rappels périmés, pause prioritaire, décisions système, fin annulée, arrêt complet.
6. Plafonds de localisation, suites ciblées, passe complète.

## Risques

| Risque | Garde |
|---|---|
| Vue non rafraîchie (état publié déplacé) | relais `objectWillChange` ; `ContentSearchStatusLine*`, `ContentSearchHeaderLayoutTests` |
| Ordre des effets d'un nouvel état changé | `AppModel.applySemanticIndexingStatus` reste l'unique entrée ; la session enregistre puis l'hôte applique |
| Cycle de rétention session ↔ hôte | hôte `weak` ; tâches en `[weak self]` comme aujourd'hui |
| Horloge corrigée qui casse un test reposant sur le saut | suites `SemanticAutoStart`, `SemanticPauseResume`, `SemanticTextEncoderLifecycle` |
| Arrêt complet qui change un test | passe complète ; aucun test ne lit la session après `shutDown` |
