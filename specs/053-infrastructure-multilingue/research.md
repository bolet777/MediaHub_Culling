# Research — slice 053 (infrastructure multilingue, français seul livré)

**Date** : 2026-12-13  
**Suite** : slice 054 (traduction anglaise du catalogue)

## 1. Source unique de langue

| Élément | Rôle |
|---------|------|
| `AppLanguage` (`CullingCore`) | Résolution système → langue livrée ; `shippedLanguages = [.fr]` (une ligne pour ajouter `.en` en 054) |
| `AppLanguage.presentationLocale` | `fr` → `fr_FR`, `en` → `en_US` |
| `AppLocale.formatting` | Lecture seule, dérivée de `AppLanguage.current` |
| `L10n.locale` | Lecture seule (setter mappe vers `AppLanguage` pour les tests) |
| Démarrage | `CullingMain.main()` appelle `AppLanguage.bootstrapForRunningApp()` avant SwiftUI |

### Résolution `resolveDisplayLanguage`

- Paramètre injectable `shipped:` (défaut `shippedLanguages`).
- Préférences vides → `fr`.
- `Bundle.preferredLocalizations(from:forPreferences:)` : **`from:`** = codes des langues **livrées** (disponibles), **`forPreferences:`** = liste **utilisateur**. L’ancien appel (inversé) faisait choisir `fr` avant `en` pour `["en-US","fr-FR"]` quand les deux étaient livrés.
- Le premier code renvoyé par Foundation doit encore correspondre à une préférence utilisateur explicite (sinon `["de"]` seul retomberait à tort sur `en`).
- **`bundle.localizations`** : le filtre initial (intersection livré × localisations du bundle) est **retiré**. Sur le `.app` assemblé à la main, `Bundle.main.localizations` ne reflète pas toujours le catalogue embarqué dans `MediaHubCulling_MediaHubCulling.bundle` ; filtrer pouvait vider la liste et contourner la résolution. Les langues livrées sont la source de vérité ; `bundle` reste en paramètre pour les tests futurs.

Sur un Mac en anglais avec seulement `fr` livré : préférences `en-US` ne matchent pas → `fr`.

## 2. Prévisualisation anglaise (non livrée)

- Variable **`CULLING_FORCE_LANGUAGE=en`** (debug, tests : `AppLanguage.forcedLanguageForTests`).
- `run-app.sh` transmet la variable avec `open --env CULLING_FORCE_LANGUAGE=…` (sinon `open` ne propage pas l’environnement du shell). Ignorée si `CULLING_CONFIGURATION=release` (message stderr).
- Ignorée en **Release** dans le binaire (`#if DEBUG` dans `forcedLanguageFromEnvironment`).
- Journal debug au démarrage (`NSLog`, Console.app) : `Langue d'affichage : en (forcée)`.

## 3. Formats et tri

| Zone | Changement |
|------|------------|
| `Format.bytes` | `ByteCountFormatStyle` + `AppLocale.formatting` (plus `ByteCountFormatter` sans locale) |
| Collections manuelles / intelligentes | tri par nom : `AppLocale.formatting` (déjà le cas, renommage) |
| Personnes | `String.compare(… locale: AppLocale.formatting)` au lieu de `.lowercased()` |
| Rapprochements (noms dérivés) | `AppLocaleSorting.caseInsensitiveAscending` |
| Mots-clés bibliothèque | tri sur `pathKey` normalisé (donnée technique, inchangé) |
| `PeriodText.monthNames` | déjà `DateFormatter` + `AppLocale.formatting` |

## 4. Textes persistés (audit)

Recherche `L10n` / chaînes catalogue dans `CullingCore` et `CullingMedia` : **aucune écriture SQLite ou fichier** de texte localisé.

| Donnée | Stockage |
|--------|----------|
| Collections | `name` / `name_key` saisis par l’utilisateur ou dérivés d’une règle (pas de clé catalogue en base) |
| Personnes / mots-clés | `name_key`, `display_name` issus des fichiers image |
| Bibliothèques | nom du dossier / signet |
| Décisions, filtres | codes et JSON de règle, pas de libellés UI |

Aucune migration de schéma ; lecture tolérante de l’existant inchangée.

## 5. Info.plist et ressources système

- `Scripts/run-app.sh` et `install-app.sh` : `CFBundleDevelopmentRegion` = `fr`, `CFBundleLocalizations` = `fr` (inchangé).
- `Resources/AppInfoPlistStrings/{fr,en}.lproj/InfoPlist.strings` : prêts dans le dépôt ; **non copiés** par les scripts en 053 (hors périmètre modification scripts). Pas de `NS*UsageDescription` aujourd’hui.

## 6. Garde-fous tests (054)

| Test | Fichier |
|------|---------|
| (a) Pas de `[TEST` ni copie du `fr` hors allowlist pour langues **livrées** | `AppLanguageInfrastructureTests` |
| (b) Complétude / pluriels / parité arguments | `LocalizationCatalogTests` (langues = `shippedLanguages`) |
| (c) `shipped ⊆ catalogue ⊆ CFBundleLocalizations` (scripts) | `AppLanguageInfrastructureTests` |

Allowlist identité fr/en : `Tests/Support/shipped-translation-identity-allowlist.json`.

## 7. Grep locales en dur (post-053)

| Fichier | Statut |
|---------|--------|
| `AppLanguage.swift` | Seul endroit des identifiants `fr_FR` / `en_US` |
| Tests (`LocalizationCatalogTests`, …) | `Locale(identifier:)` pour scenarios injectés — accepté |
| `ISO8601DateFormatter` (horodatages techniques) | Non UI, inchangé |