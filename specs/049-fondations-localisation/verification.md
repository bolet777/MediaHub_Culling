# Vérification — slice 049 (fondations localisation)

**Date de clôture code** : 2026-12-13

## Tests automatisés (exécutés par l'agent)

| Profil | Commande | Mur (s) | passed | skipped | failed | Résultat |
|--------|----------|--------:|-------:|--------:|-------:|----------|
| core | `./Scripts/test.sh core` | **20** | **474** | **3** | **0** | OK |
| fast | `./Scripts/test.sh fast` | **75** | **1355** | **52** | **0** | OK |
| integration | `./Scripts/test.sh integration` | **279** | **1964** | **56** | **0** | OK |
| full | `./Scripts/test.sh full` | **368** | **2200** | **81** | **0** | OK |

Compilation : `swift build --build-tests` — **OK** (2026-12-13).

### Suites ajoutées / modifiées (049)

| Suite | Exécutée dans | Décompte (typique) |
|-------|---------------|---------------------|
| `LocalizationCatalogTests` | fast+ | **7** tests |
| `EmbedLocalizationBundleScriptTests` | fast+ | **2** tests (Debug + Release si bundle Release présent) |
| `LocalizationTestSupport` | fast+ | observateur XCTest (pas de cas dédié) |
| `InstallAppScriptTests` / `RunAppScriptTests` | integration / full | vérifie `CULLING_BUILD_BIN` dans le source des scripts |

Contrôles catalogue : complétude `fr`, pluriels découverts automatiquement, clés code ↔ catalogue, `resolveStringsBundle(main:)` avec / sans bundle embarqué.

Contrôle `fr_FR` : `rg 'Locale\(identifier: "fr_FR"\)' Sources/` → uniquement `AppLocale.swift`, `L10n.swift`.

## Mesures (spike)

Voir [research.md](research.md) §2 : bundle SwiftPM, copie via `CULLING_BUILD_BIN`, test Release embarqué si `.build/out/Products/Release/…bundle` existe.

## Essais manuels (distincts des tests automatisés ci-dessus)

| Essai | Statut |
|-------|--------|
| `./Scripts/run-app.sh` | Essai manuel de Cyril, 2026-12-13 : essais rapides, aucun défaut constaté. Signature `codesign --verify --strict` non rapportée. |
| `./Scripts/install-app.sh` sur `/Applications` | Essai manuel de Cyril, 2026-12-13 : essais rapides, aucun défaut constaté. Vérification explicite du bundle sous `Contents/Resources` non rapportée. |
| Essai manuel UI des chaînes pilotes | Essai manuel de Cyril, 2026-12-13 : essais rapides, aucun défaut constaté. |

## Constitution

Principe **VII** appliqué — version **2.11.0**, amendement **2026-12-13** (clause transitoire slice 050).

## Réserves maintenues

- Migration massive des textes : slice **050** ([inventory.md](inventory.md)).
- Anglais produit ; valeurs `[TEST en]` du catalogue à remplacer en slice **051**.
- `L10n.locale` et `AppLocale.formatting` à unifier (une seule source).
- `Format.bytes` / `ByteCountFormatter` selon la locale de l'app.
- `forbiddenWords` et autres dépendances logique↔texte : voir inventaire §3.
- Bundle **Release** exercé automatiquement seulement si le produit Release est déjà compilé (`EmbedLocalizationBundleScriptTests`) ; pas le parcours complet `install-app.sh` instrumenté au-delà de l'essai manuel de Cyril.