# Vérification — slice 050 (lots F et A)

**Date** : 2026-12-13 (correctifs clôture)

## Tests automatiques

| Profil | Résultat | Détail |
|--------|----------|--------|
| `fast` | OK | **1369** passés, **52** ignorés, **0** échec (~90 s) après correctifs cliquet / chips catalogue / persistance codes |
| `full` | OK | **2215** passés, **81** ignorés, **0** échec (~483 s) — `./Scripts/test.sh full` le 2026-12-13 après correctifs chips `TechnicalChip.*` et cliquet |

## Cliquet (littéraux français)

- Heuristique : `Tests/Support/LocalizationLiteralScanner.swift` — tous les littéraux `"…"` dans `Sources/{MediaHubCulling,CullingCore,CullingMedia}`, hors `//` et `///`, hors arguments directs `L10n.*`, hors identifiants techniques, `String(format:)`, `error.localizedDescription`, etc.
- Plafonds : `Tests/Support/localization-literal-ceiling.json` (généré par `Scripts/measure-localization-literals.py`, aligné sur le scanner Swift).
- **Référence de départ (051/052)** : **697** littéraux comptés, **37** fichiers > 0, **227** fichiers suivis ; lots **F** et **A** à **0** (exemptions nommées dans le JSON — voir `research.md` §3).
- Cliquet serré : échec si le compte **diminue** sans abaisser le plafond.

## Couverture assertions françaises retirées des tests bibliothèque

- Script : `Scripts/verify-french-test-coverage.sh <commit-référence>` (version de clôture 051 : diff non vide sur `Tests/CullingCoreTests`, `Tests/CullingMediaTests` et `Tests/MediaHubCullingTests` → présence dans `Tests/` ou `Localizable.xcstrings`). Voir [vérification 051](../051-migration-textes-phase2/verification.md).
- Pour reproduire après le commit 050 : `./Scripts/verify-french-test-coverage.sh de1afad`.
- Résultat : **OK — 32** phrases couvertes (2026-12-13).

## Assertions françaises (tests)

Règle : aucune **valeur française attendue** modifiée sauf changement de signature/API testée.

- **CullingCore / CullingMedia** : assertions produit déplacées vers **codes/clés** + **MediaHubCullingTests** (`CoreModelL10nTests`, `KeywordWriteFailureL10nTests`, `TechnicalUnsupportedFrenchTests`, etc.).
- **`TechnicalJobTests`** : format non pris en charge — `errorText` nil ; libellé « unsupported » vérifié côté app (`TechnicalL10n`).
- Phrases clés conservées : « JPEG écrit · DNG : dans Culling uniquement », « la hiérarchie n'est pas écrite », chips `Indisponible` / `Intermédiaire` / `Plutôt claire`.

## Persistance base (`failure_reason` mots-clés)

- Écriture : codes `KeywordWriteFailureKind.storageCode` uniquement (plus de `KeywordWriteL10n.failureMessage` en base).
- Lecture : `KeywordWriteFailureKind.fromStored` + message générique pour valeur inconnue.
- Tests : `KeywordFailureReasonStorageTests`, `KeywordWriteFailureL10nTests`.

## Manuel (Cyril)

**2026-12-13** — Essais manuels de Cyril via `./Scripts/run-app.sh`, **distincts** des tests automatiques ci-dessus : barre de décision, notes, groupe, refus HEIC, statuts d'écriture couple JPEG/DNG, messages d'échec mot-clé après historique français en base. Aucun défaut constaté sur ces points.

**Réserves maintenues** : exemptions cliquet nommées (lot F), **697** littéraux / plafonds restants (lots **B–G**, slices **051** / **052**), règle « aucune assertion française attendue modifiée » dans les tests produit.

## Clôture

Slice **050 phase 1** (lots **F** et **A**) : **close avec réserves** le 2026-12-13 — commit local ; pas de push.