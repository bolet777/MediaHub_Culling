# Research — slice 049 (bundle et lecture du catalogue)

**Date** : 2026-12-13  
**Périmètre** : livraison du `Localizable.xcstrings` dans le `.app` assemblé à la main, lecture sous `swift test`, signature inchangée.

## 1. Synthèse et choix

| Contexte | Mécanisme retenu |
|----------|------------------|
| Compilation SwiftPM | `resources: [.process("Resources")]` sur la cible `MediaHubCulling` → catalogue compilé dans `MediaHubCulling_MediaHubCulling.bundle` (`.strings` + `.stringsdict` par langue) |
| `swift test` | `L10n` utilise `Bundle.module` en repli quand `Bundle.main` n’a pas le bundle auxiliaire (exécuteur XCTest) |
| `./Scripts/run-app.sh` / `install-app.sh` | `Scripts/embed-localization-bundle.sh` copie ce bundle vers `Contents/Resources/MediaHubCulling_MediaHubCulling.bundle` **avant** `embed-semantic-model.sh` et `codesign` |
| Lecture runtime | `L10n` : clés plates via `String(localized:…)` ; pluriels via `localizedString` + `String(format:locale:)` sur le `.lproj` de la locale active |
| Info.plist | `CFBundleDevelopmentRegion` = `fr`, `CFBundleLocalizations` = `fr` |

**Contrôle mesuré** : `LocalizationCatalogTests.testStagedAppBundleResolvesCatalogLikeRunAppScript` copie le bundle comme le script d’embarquement et vérifie `Format.photoCount(1) == "1 photo"`.

## 2. Mesures (build local)

- Artefact SwiftPM (debug) :  
  `.build/out/Products/Debug/MediaHubCulling_MediaHubCulling.bundle/Contents/Resources/fr.lproj/`  
  contient `Localizable.strings` (clés pilotes) et `Localizable.stringsdict` (`Format.photoCount`, `GroupActionText.panelTitle`, `RatingText.notesCleared`).
- Copie vers un `.app` de staging : même contenu lisible via `Bundle(url:)` sur le chemin `Contents/Resources/…bundle`.
- Variable `CULLING_BUILD_BIN` (tests / CI) évite un second `swift build` concurrent depuis `embed-localization-bundle.sh`.

## 3. Alternatives écartées

| Alternative | Raison de l’écart |
|-------------|-------------------|
| Ne copier que le binaire + icône, compter sur `Bundle.module` dans l’exécutable | Le binaire SwiftPM ne contient pas les ressources ; `Bundle.main` du `.app` ne les voit pas |
| Lien symbolique du bundle aux produits `.build` | Fragile hors machine de dev ; casse la reproductibilité de la signature et des tests d’intégration |
| `.strings` / `.lproj` maintenus à la main | Hors format retenu (`.xcstrings`, pluriels catalogue) ; double source de vérité |
| Mettre le bundle auxiliaire uniquement dans `Contents/MacOS/` | Non conventionnel ; `L10n` résout déjà `Resources/` comme Xcode |
| Catalogue dans `CullingCore` / `CullingMedia` | Règle slice 049 : texte visible seulement dans `MediaHubCulling` (050 migre les enums) |

## 4. Pluriels avec nombre formaté

`Format.photoCount` utilise une **substitution** `stringsdict` (`%1$#@count@` + `%2$@` dans les formes) pour conserver le séparateur de milliers français (`AppLocale`) tout en appliquant la règle pluriel du catalogue. Valider : `LocalizationCatalogTests.testFrenchPilotStringsMatchPriorLiterals` (`1 234 photos`).

## 5. Locale de test

`LocalizationTestSupport.swift` enregistre un `XCTestObservation` qui force `AppLocale.useFrenchForTests()` et `L10n.resetForTests()` avant chaque cas — déterminisme quel que soit le réglage système.

## 6. Suite

- **050** : migration massive selon [inventory.md](inventory.md).  
- **051** : anglais produit dans le catalogue + `CFBundleLocalizations`.