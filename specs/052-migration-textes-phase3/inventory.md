# Inventaire — migration des textes (clôture 052)

**Date** : 2026-12-13

**Méthode** : `LocalizationLiteralCeilingTests` + `Scripts/measure-localization-literals.py`.

## État après slice 052

| Lot | Statut | Littéraux (cliquet) |
|-----|--------|-------------------|
| **C** — recherche par contenu | Fait | **0** (`ContentSearchText.swift`) |
| **E** — viewer, comparaison, drag, grille | Fait | **0** (fichiers lot E) |
| **G** — shell app, notices, erreurs | Fait | **0** (`MediaHubCullingApp.swift`, `AppShellText.swift`) |

**Total** : **0** / 228 fichiers suivis (exemptions techniques inchangées : HEIC diagnostics, `MetadataReader`, legacy DB, etc.).

## Backlog slice 053 (anglais et hors `Sources/` UI)

| Sujet | Détail |
|-------|--------|
| **`[TEST en]`** | Remplacer par traduction produit ; déclarer `en` dans `CFBundleLocalizations`. |
| **`ForbiddenJudgementWords`** | Listes `en` (et autres langues déclarées) pour les tests de non-jugement. |
| **`InfoPlist.strings`** | Noms et descriptions d'usage macOS (`CFBundleDisplayName`, `NS*UsageDescription`, etc.) si localisés. |
| **Titres de fenêtre système** | Ex. `Window("MediaHubCulling", …)` — identifiant produit ou clé catalogue selon politique 053. |
| **Textes d'entitlements / provisioning** | Hors runtime app ; documenter si traduction requise. |
| **Scripts** (`Scripts/*.sh`) | Messages stderr/stdout FR — hors principe VII (constitution). |
| **Specs / contrats** | Français normatif pour relecture ; référencer clés catalogue où pertinent. |
| **`L10n.locale` / `AppLocale` / `Format.bytes`** | Unification locale affichée (déjà noté en 049–051). |

Migration française **UI Sources** : **terminée** (constitution 2.11.1, principe VII sans clause transitoire).