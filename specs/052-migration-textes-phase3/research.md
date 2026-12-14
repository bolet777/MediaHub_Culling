# Research — slice 052 (lots C, E, G)

**Date** : 2026-12-13

## Lots migrés

| Lot | Fichiers | Mécanisme |
|-----|----------|-----------|
| **G** | `MediaHubCullingApp.swift` → `AppShellText.swift` | Menus, panneaux, `notice` / `keywordError` / `decisionError` : clés stables + `plain(cause)` pour `error.localizedDescription` (texte système non localisé par l'app). |
| **C** | `ContentSearchText.swift` | ~187 clés `ContentSearchText.*` ; moteur et tokenizer inchangés ; `ContentSearchL10n` / `ContentWeakMatchCopyKey` inchangés. |
| **E** | `ViewerText`, `CompareText`, `PhotoDragSupport`, `PhotoGrid`, `PhotoPreview`, `PhotoComparison`, `PhotoViewer`, `ViewerCanvas` | `L10n` ; `PhotoGridChrome` pour bandeau « À vérifier » et libellés accessibilité. |

## Mots de jugement

`ForbiddenJudgementWords` + `ForbiddenJudgementScan` dans `Tests/Support`. Domaines `viewer`, `compare`, `contentSearch`, `technical`. Plus aucune liste dans `Sources/` (`TechnicalForbiddenWords` retiré de `TechnicalJob.swift`). Tests bouclent sur `declaredLanguages()` (fr seul jusqu'en 053).

## Cliquet

`LocalizationLiteralCeilingTests` / scanner **structurel** : **0** littéral hors exemptions nommées ; plafonds JSON tous à 0. Mesure historique FR **226 → 0** ; correctif clôture : 5 fuites ASCII (`Annuler`, `Ajouter`) visibles en structurel uniquement (voir [verification.md](verification.md)).

## Format `String(format:)`

Les chaînes catalogue passées à `L10n.text(_:arguments:)` échappent les signes `%` littéraux en `%%` (ex. `100 %%`, `Seulement %lld %% des`).

## Constitution

Amendement **2.11.1** (PATCH) : retrait de la clause transitoire slice 050 au principe VII, appliqué une fois le cliquet absolu vert.

## `ContentSearchText.allUserFacingStrings` et unités d'exemple

La liste `allUserFacingStrings` sert aux tests V-21 (mots interdits, pas de scores décimaux). Les appels `Header.*(…, unit: "photos" | "prises de vue")` aux lignes ~557–559 n'étaient **pas** utilisés en production : le paramètre `unit` vient du modèle (`BrowseEntry` / corpus) à l'exécution. Ces trois chaînes sont déplacées dans `Tests/MediaHubCullingTests/ContentSearchTextTestSamples.swift`.

## Scanner structurel (correctif clôture)

`LocalizationLiteralScanner` signale tout littéral non vide dans les contextes SwiftUI/AppKit listés (indépendamment de la langue), plus l'heuristique FR pour les retours de libellés hors UI (mots-outils sans accent, chaînes > 6 caractères avec espace et ≥ 2 indices). Le cliquet « vert » au sens **structurel** s'entend après ce correctif (voir [verification.md](verification.md)).

## Provenance personne (hors core)

`PhotoPerson.provenanceText` retiré du core ; libellé français dans `Tests/Support/PeopleTestCopy.swift` (`provenanceLabel`, `keywordSourcesLabel`). L'app n'affichait pas cette chaîne (fixtures P01–P29 uniquement).

## Erreurs paquet sémantique / tokenizer

`MSigLIPTokenizerError`, `SemanticTextBundleError`, `SemanticModelBundleError` et `SemanticTextSelfCheckError` : messages en français ou anglais technique dans `Sources/CullingMedia/`, jamais passés à l'écran. `AppModel+ContentSearchModel` intercepte les échecs d'import ou de chargement et appelle `ContentSearchText.importRefusalMessage` (clés catalogue). Exemption nommée `semantic_bundle_tokenizer_diagnostics` dans `localization-literal-ceiling.json`.

## Jointures de ponctuation (`Format.*`)

`Format.labelColonValue`, `Format.middleDotPair`, `Format.emDashPair` remplacent les concaténations ` : `, ` · `, ` — ` dans `PhotoPreview`, `ContentSearchStatusLine`, `DecisionCommandBar`.