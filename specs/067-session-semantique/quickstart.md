# Quickstart — slice 067

## Tests ciblés

```bash
swift test --filter 'AppModelSemanticIndexing|SemanticAutoStart|SemanticPauseResume|SemanticBackgroundRobustness|ContentSearchCorpusCache|ContentSearchRefresh|ContentSearchNoWrite|ContentSearchAnalysis|IndexingResponsiveness|ContentSearchExploration|ContentSearchModel|ContentSearchHeaderLayout|ContentSearchStatusLine|SemanticAnalysisTestDoubles|SemanticModel|SemanticSearchSession'
```

Horloge factice, 20 fois :

```bash
for i in $(seq 20); do swift test --filter SemanticAnalysisTestDoublesTests/testFakeAutoStartClockAdvances 2>&1 | grep -E "' (passed|failed)"; done
```

## Contrôle manuel

Bibliothèque de test ou copie seulement ; modèle synthétique ou temporaire.

1. `./Scripts/run-app.sh --isolated`, ouvrir une bibliothèque, passer en mode Contenu.
2. Lancer l'analyse : progression et estimation s'affichent.
3. Mettre en pause : l'analyse s'arrête, « Reprendre » s'affiche ; attendre une minute : rien ne repart.
4. Reprendre : l'analyse continue.
5. Changer de bibliothèque pendant l'analyse : elle s'arrête ; revenir : le compte à rebours du démarrage automatique (si activé) repart.
6. Lancer une recherche par contenu : résultats comme avant.
7. Quitter l'application pendant une analyse : fermeture sans attente anormale.
