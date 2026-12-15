# Quickstart — slice 068

## Tests ciblés

```bash
swift test --filter 'SemanticIndex|SemanticSearchCorpus|SemanticSearchTypes|EmbeddedSemanticMigration|SemanticInvalidation|SemanticCoexistence|SemanticPriorityAdmission|SemanticCapturePairResolution|ContentSearchCorpusCache|AppModelSemanticIndexing|SemanticBackgroundRobustness'
```

Concurrence, 30 fois :

```bash
for i in $(seq 30); do swift test --skip-build --filter SemanticIndexFileMutationTests/testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector 2>&1 | grep -E "' (passed|failed)"; done
```

Inventaire public (diff vide attendu) :

```bash
cat Sources/CullingCore/SemanticIndex*.swift | grep -E '^\s*public ' | sed -E 's/^ +//' | sort
```

## Contrôle manuel

Aucun (audit) : comportements non graphiques, couverts par données temporaires. Optionnel : `./Scripts/run-app.sh --isolated`, analyser une bibliothèque de test, lancer une recherche par contenu.
