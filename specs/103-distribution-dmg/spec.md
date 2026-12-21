# Feature Specification: Distribution DMG notarisé et GitHub Release

**Created**: 2026-12-21

**Status**: Outillage livré le 2026-12-21, vérifié par la passe complète et `./publish.sh --dry-run` ([verification.md](verification.md)). Première publication réelle à lancer par l'auteur.

**Input**: demande de l'auteur du 2026-12-21 : reproduire la chaîne de distribution de PlotPilot. Build Release, `.app` signé Developer ID et notarisé, DMG (app + raccourci Applications) signé, notarisé et agrafé, GitHub Release via `gh`. Lien stable dans le README : `https://github.com/bolet777/MediaHub_Culling/releases/latest/download/MediaHubCulling-macos-arm64.dmg`. Publication manuelle depuis le Mac de l'auteur, arm64 seulement, pas de GitHub Actions. Ni le DMG ni le `.app` ne sont versionnés.

## Décisions

- **D1 — Modèle embarqué, réserve levée.** L'auteur lève BLOQUANT-L1 et BLOQUANT-L2 (045) le 2026-12-21. Le checkpoint `google/siglip-base-patch16-256-multilingual`, révision `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6`, est publié sous Apache-2.0 (fiche Hugging Face ; le dépôt HF n'a pas de fichier LICENSE). L'app embarque le paquet v2 et, dans `Contents/Resources/Licenses/` : le texte Apache-2.0, l'avis de modification (conversion Core ML FP16), l'attribution, la licence MIT de l'app, la licence Pillow et les licences des dépendances Swift résolues. Le paquet du modèle n'est pas modifié (ses empreintes restent vérifiées).
- **D2 — Identifiant conservé.** `com.mediahub.MediaHubCulling` : même conteneur sandbox, même catalogue, mêmes signets. Une copie Developer ID remplace une copie Apple Development de la même équipe sans perte d'accès.
- **D3 — Version unique.** `Config/version.env` porte `MARKETING_VERSION` (X.Y.Z → `CFBundleShortVersionString`, tag `vX.Y.Z`) et `BUILD_NUMBER` (entier → `CFBundleVersion`, augmenté à chaque release). Lu par `sed`, jamais exécuté. `run-app.sh` et `assemble-app.sh` le lisent ; plus de `0.1.0` en dur. Première release : `0.1.0`, build `1`.
- **D4 — Assemblage factorisé.** `Scripts/assemble-app.sh` compile en Release et assemble un bundle **non signé** (binaire, icône, Info.plist, localisation, modèle, licences). `install-app.sh` l'appelle et garde sa signature, son contrôle d'équipe et son remplacement. `run-app.sh` reste séparé (Debug, copie isolée, modèle facultatif) ; seule sa version change.
- **D5 — Signature et notarisation.** Identité « Developer ID Application » du trousseau, choisie par empreinte, jamais affichée. `codesign --options runtime --timestamp` avec `Config/MediaHubCulling.entitlements`. Le bundle ne doit contenir qu'un Mach-O (le binaire) ; sinon refus. Notarisation par `xcrun notarytool submit --wait` avec le profil `MEDIAHUB_NOTARY_PROFILE` (défaut `mediahub-notary`), agrafe, `stapler validate`, `spctl`. Le journal d'un refus va dans `dist/`, pas à l'écran.
- **D6 — DMG.** `dist/MediaHubCulling-<version>-macos-arm64.dmg` : volume « MediaHub Culling », l'app et un lien vers `/Applications`, UDZO. Signé, notarisé, agrafé. Notes de version écrites à côté.
- **D7 — Release.** Deux assets : le DMG versionné et sa copie au nom stable `MediaHubCulling-macos-arm64.dmg`. `gh release create vX.Y.Z --latest --target <commit>`. Une release existante n'est jamais écrasée.
- **D8 — Gardes de `./publish.sh`.** Refus si : pas sur `main`, dossier non propre, `origin/main` pas ancêtre de `HEAD`, tag présent en local ou sur `origin`, version ou build non augmentés par rapport au dernier tag `v*`, `gh` non connecté, pas de certificat Developer ID, profil notarytool absent, paquet sémantique absent. `./Scripts/test.sh full` avant le build ; arrêt si rouge. Confirmation « oui » au terminal avant `git push` et avant `gh release create` ; refus sans terminal.
- **D9 — `--dry-run`.** Gardes, tests, assemblage, signature Developer ID, DMG signé dans `dist/`. Pas de notarisation, pas de push, pas de release. Les gardes d'état Git (branche, dossier propre, `origin/main`) deviennent des avertissements pour pouvoir essayer avant le commit de la slice ; `gh` et le profil notarytool absents aussi. `--skip-tests` n'est accepté qu'avec `--dry-run`.
- **D10 — Secrets.** Aucun identifiant (Apple ID, équipe, empreinte, mot de passe) n'est affiché, écrit ou commité. Le profil notarytool reste dans le trousseau. Pas de `set -x`.

## Requirements

- **FR-001** : `./publish.sh` produit un DMG notarisé et agrafé contenant une app notarisée et agrafée, et le publie sur une GitHub Release `vX.Y.Z` marquée la plus récente.
- **FR-002** : le lien `releases/latest/download/MediaHubCulling-macos-arm64.dmg` sert toujours la dernière release.
- **FR-003** : `dist/` est ignoré par Git ; aucun binaire n'est commité.
- **FR-004** : `install-app.sh` et `run-app.sh` gardent leur comportement (destination, remplacement, arrêt sans force, catalogue intact).
- **FR-005** : les licences de D1 sont dans le bundle ; chaque dépendance de `Package.resolved` a son texte de licence.
- **FR-006** : gardes, confirmations et mode `--dry-run` de D8 et D9.
- **FR-007** : messages des scripts en français ; README en anglais comme l'existant.

## Prérequis (une fois)

- `gh auth login`.
- Certificat « Developer ID Application » dans le trousseau.
- Profil notarytool : `xcrun notarytool store-credentials mediahub-notary --apple-id <Apple ID> --team-id <ID équipe>` (le mot de passe d'app est demandé par l'outil).
- Paquet sémantique v2 dans `.vendor/semantic-msiglip-paquet-v2` ou `MEDIAHUB_SEMANTIC_MODEL_SOURCE` ([045](../045-modele-embarque/quickstart.md)).

## Tests

`PublishScriptTests` (version, gardes, `--dry-run` sans notarisation ni push ni release, confirmations, pas d'identité affichée, licences de chaque dépendance), `InstallAppScriptTests` et `EmbedSemanticModelScriptTests` adaptés à `assemble-app.sh`.

## Hors périmètre

Intel et binaire universel, GitHub Actions, mises à jour automatiques (Sparkle), écran des licences dans les Réglages, fond ou mise en page personnalisés du DMG, changement d'identifiant.
