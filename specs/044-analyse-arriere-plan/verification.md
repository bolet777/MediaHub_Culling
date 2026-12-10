# Vérification slice 044 — analyse en arrière-plan

**Date** : 2026-12-10  
**Commit** : `2a740ec` (feat(044): état d'analyse unifié, indicateur global et robustesse)

## Portée clôturée (T020–T033)

| Zone | Preuve |
|------|--------|
| Présentation unique S0–S6 + compte à rebours auto | `ContentSearchAnalysisPresentation.swift`, `ContentSearchAnalysisPresentationTests` |
| ETA fenêtre 60 s | `SemanticThroughputTracker`, `AppModel+SemanticThroughput`, textes `ContentSearchText.Analysis` |
| Indicateur global hors Contenu | `LibraryWindow.swift` (`semantic-analysis-global`) |
| Robustesse bib. / recovery | `SemanticBackgroundRobustnessTests`, `SemanticPauseResumeTests`, `AppModel+SemanticIndexing` |
| Démarrage auto conditionnel (V-44-13) | `SemanticAutoStartTests` ; 042 : `ContentSearchAnalysisTests.testLaunchDoesNotAutoStartIndexingImmediately` |
| Réactivité sous indexation | `IndexingResponsivenessTests.testDecisionDuringSemanticIndexingIsNotRefused` |

## Tests automatisés

```bash
swift build
swift test   # réserve : IndexingResponsivenessTests.testAFailingDecisionDuringIndexing… (verrou SQLite, préexistant)
./Scripts/run-app.sh --build
codesign --verify .build/.../MediaHubCulling.app
```

## Matrice (extrait)

Voir [contracts/validation.md](contracts/validation.md). V-44-09 à V-44-15 couverts par les suites ci-dessus.

## Essai manuel

[checklists/essai-manuel.md](checklists/essai-manuel.md) — **à faire par l’utilisateur** (Release, auto-start, pause, fluidité, VoiceOver).

## M10

[measures.md](measures.md) : défilement et recherche pendant analyse — **essai manuel utilisateur**.

## Réserve anti-flap (T019)

Reprise auto système après 30 s si conditions favorables : implémentée (`AppModel+SemanticPause.swift`) ; pas d’essai thermique réel requis en CI.