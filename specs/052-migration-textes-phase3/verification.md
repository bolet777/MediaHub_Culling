# Vérification — slice 052 (lots C, E, G)

**Date** : 2026-12-13 (nettoyage final + commits)

## Cliquet

| Métrique | Avant 052 | Après lots C/E/G | Après nettoyage final |
|----------|----------:|-----------------:|----------------------:|
| Littéraux (mesure historique / FR) | **226** | **0** | **0** |
| Littéraux **structurels** (scanner UI) | — | heuristique FR seule | **0** (`nonzero=0`, 228 fichiers) |
| Fichiers non nuls | **10** | **0** | **0** |
| Entrées catalogue | **1 005** | **1 294** | **1 297** (+ `Format.labelColonValue`, `Format.middleDotPair`, `Format.emDashPair`) |

`LocalizationLiteralCeilingTests` + `LocalizationLiteralScannerTests` : cliquet **structurel** + heuristique FR (retours de libellés hors UI). **7** exemptions nommées dans `localization-literal-ceiling.json` (dont `semantic_bundle_tokenizer_diagnostics`) ; `testExemptionEntriesReferenceExistingFiles`.

### Scanner — fuites UI, heuristique, `Person`

| Étape | Détail |
|-------|--------|
| Fuites ASCII (structurel, avant L10n) | `Annuler` ×4, `Ajouter` ×1 (table précédente) |
| Heuristique renforcée (avant retrait core) | `Person.provenanceText` (`"\(sources.text) · zone de visage / nom seul"`) **détecté** après ajout mots-outils (`zone`, `de`, `seul`, `image`, …) |
| Après nettoyage final | **0** violation |

### Signatures (assertions françaises inchangées)

| Avant | Après |
|-------|--------|
| `PhotoPerson.provenanceText` | `PeopleTestCopy.provenanceLabel(sources:hasZone:)` ou `PhotoPerson.provenanceLabel` (extension test) |
| `"\(row.label) : \(row.value)"` (accessibilité) | `Format.labelColon(_:_:)` → `Format.labelColonValue` |
| `"\(primary) · \(secondary)"` | `Format.middleDotPair` |
| `"\(name) — \(why)"` (détail échec groupe) | `Format.emDashPair` |

## Fuites signalées (architecte / Cyril) — corrigées

- `Button("Annuler", …)` → `FilterBarText.cancel`.
- `panel.prompt = "Ajouter"` → `AppShellText.chooseFolderPanelPrompt`.

## Test spécificateurs non résolus

`LocalizationCatalogSpecifierTests` : rendu via `L10n.text` / `L10n.plural` / `L10n.photoCount` ; échec si spécificateurs visibles (`%%`, `%@`, …).

## Tests automatiques

- `./Scripts/test.sh fast` : **1 379** réussis, **53** ignorés, **0** échec (~94 s).
- `./Scripts/test.sh full` : **2 224** réussis, **82** ignorés, **0** échec (~437 s).
- `./Scripts/verify-french-test-coverage.sh 281a1c0` : **OK — 15** phrases retirées couvertes.
- `PhaseTwoLocalizationTests.testFormatPunctuationJoinersFrench` : jointures `Format.*`.
- Correctif catalogue : `%%` pour les `%` littéraux dans `String(format:)`.

Aucune assertion française existante modifiée (valeurs attendues identiques ; seules les signatures ci-dessus).

## Mots de jugement

- `ForbiddenJudgementWords` / `ForbiddenJudgementScan` dans `Tests/Support`.
- **Aucune** liste dans `Sources/`.

## Constitution

**2.11.1** (PATCH) : clause transitoire slice 050 retirée. Cliquet vert au sens **structurel** + heuristique libellés.

## Manuel (Cyril)

**2026-12-13**, essais manuels de Cyril via `./Scripts/run-app.sh`, distincts des tests automatisés : recherche par contenu (statuts, bandeau « rien ne ressort », boutons « Annuler » des dialogues modèle et batterie), vue agrandie et comparaison (zoom, « 100 % », budget de refus), glisser-déposer vers une collection, notices et erreurs courantes (décision, ajout, retrait), menus et bouton « Ajouter » du sélecteur de dossier. Aucun défaut constaté.

## Réserves

- Séparateurs de liste (`", "`, `" · "`, `" › "`) non revus pour l'anglais (slice **054**).
- Exemptions nommées listées dans `localization-literal-ceiling.json` + `research.md` (§ tokenizer / paquet sémantique).
- Heuristique lexicale conservée pour les retours de libellés hors constructeurs UI.
- Anglais catalogue **053**, `InfoPlist.strings`, titres fenêtre système, entitlements (voir `inventory.md` § 053).

## Clôture

Slice **052 phase 3** : migration FR terminée — commit local, sans push.