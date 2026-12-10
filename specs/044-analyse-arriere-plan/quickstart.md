# Quickstart — slice 044

## A. Tests automatisés (obligatoire à la clôture)

```bash
swift test --filter SemanticAnalysisPolicyTests
swift test --filter SemanticAnalysisTestDoublesTests
swift test --filter SemanticAutoStartTests
swift test --filter SemanticPauseResumeTests
swift test --filter SemanticWorkerCapPolicyTests
swift test --filter ContentSearchAnalysisPresentationTests
swift test --filter ContentSearchAnalysisTests   # après adaptation V-24
```

Fondation politique (passe 1, sans comportement app) : `SemanticAnalysisPolicyTests` + doubles dans `Tests/Support/SemanticAnalysisTestDoubles.swift`.

Passe complète avant clôture : `swift test` (0 échec régressif).

## B. Mesures Release (opt-in, avant optim perf)

```bash
swift build -c release --build-tests -Xswiftc -enable-testing
MEDIAHUB_BACKGROUND_ANALYSIS_MEASURES=1 \
MEDIAHUB_REAL_LIBRARY_ROOT=/Users/cyril/Pictures/TestMediaHubCulling \
MEDIAHUB_SEMANTIC_MODEL_ROOT=<paquet Release> \
swift test -c release --skip-build \
  --filter BackgroundAnalysisMeasuresOptInTests
```

Remplir [measures.md](measures.md) M7–M10 depuis le journal `.build/slice044-background-analysis-measures.log`.

## C. Essai manuel (utilisateur)

1. Bibliothèque test en ligne, Réglages › Avancé : **Analyser automatiquement** activé.
2. Ouvrir mode Contenu : attendre ~1 min sans cliquer Analyser → progression démarre.
3. **Pause** : vérifier libellé unique, défilement fluide, recherche possible.
4. **Reprendre** → quitter l’app → relancer → toujours en pause si pause avant quit.
5. Simuler charge (Activity Monitor) : message chaleur si possible.
6. VoiceOver : parcourir ligne d’état et Détails.

## D. Non-régression 042

- Analyse explicite et **Annuler** inchangés.
- Pas de mots interdits (`ContentSearchTextTests`).