# Vérification — slice 053 (infrastructure multilingue)

**Date** : 2026-12-13  
**Statut** : **close avec réserves** — commit local, sans push

## Bug corrigé — résolution de langue

`AppLanguage.resolveDisplayLanguage` appelait `Bundle.preferredLocalizations` avec `from:` / `forPreferences:` **inversés** par rapport au comportement attendu pour choisir la première langue **livrée** compatible avec les préférences utilisateur. Exemple : livré `[fr, en]`, préférences `["en-US","fr-FR"]` → **`fr`** avec l’ancien code, **`en`** après correctif.

**Correctifs** :

- `from:` = codes livrés (`shipped` injectable, défaut `shippedLanguages`).
- `forPreferences:` = préférences utilisateur.
- Validation : la langue retenue doit apparaître dans les préférences utilisateur (évite `["de"]` → `en`).
- Suppression du filtre `bundle.localizations` (documenté dans [research.md](research.md)).

## Correctif — `CULLING_FORCE_LANGUAGE`

`open "$app_dir"` ne transmet pas l’environnement du shell. `run-app.sh` utilise `open --env CULLING_FORCE_LANGUAGE=…` en debug si la variable est définie ; message et pas de `--env` en `release`.

Journal debug application (`NSLog`, clés `DebugBootstrap.*`) : `Langue d'affichage : <code> (forcée)` — visible dans Console.app, pas dans le terminal du lanceur.

## Tests ajoutés / étendus

| Suite | Cas |
|-------|-----|
| `AppLanguageTests` | Matrice `shipped` injectable ; régression appel Foundation inversé |
| `AppLanguageInfrastructureTests` | `testEndToEndEnglishDisplayFormsViaInjectedLanguage` |
| `RunAppScriptTests` | `open --env` conditionnel et message Release |

## Profils exécutés

| Commande | Résultat |
|----------|----------|
| `./Scripts/test.sh fast` | OK — 1394 passed, 53 skipped (~84–104 s) |
| `./Scripts/test.sh full` | OK — 2239 passed, 82 skipped (~561 s) |
| `./Scripts/verify-french-test-coverage.sh 0ceb852` | OK |

Note : une passe `fast` isolée a échoué sur `SemanticIndexerParallelTests.testParallelCancellationMidBatch` (annulation flaky) ; re-passe verte.

## Essais manuels

2026-12-13, essais manuels de Cyril via ./Scripts/run-app.sh, distincts des tests automatisés : (1) Mac en français, sans variable : rendu identique à avant (tailles de fichiers, dates, arbre des périodes, tris) ; (2) simulation d'un Mac en anglais via -AppleLanguages '(en)' : l'app reste entièrement en français ; (3) CULLING_FORCE_LANGUAGE=en : aperçu des valeurs [TEST en], formats anglais, aucune clé brute. Résultat : aucun défaut constaté.

## Réserves

- Anglais **non livré** : `shippedLanguages = [.fr]` ; traduction catalogue en **054**.
- Valeurs `[TEST en]` encore présentes dans `Localizable.xcstrings`.
- Séparateurs de liste et ponctuation (« : », « · », « › », « , ») non revus pour l’anglais.
- `Resources/AppInfoPlistStrings` fr/en prêts dans le dépôt, **non embarqués** par les scripts d’assemblage.
- Ordre des personnes en français conservé tel quel (tri binaire sur minuscules).