# Vérification slice 045 — modèle embarqué

**Statut** : **faite avec réserves le 2026-12-10**. Le build embarque le modèle, les tests automatisés passent, les mesures Release sont dans [measures.md](measures.md). L'essai dans la bibliothèque de test reste **à faire par l'utilisateur**. **BLOQUANT-L1** et **BLOQUANT-L2** : levés par l'auteur le 2026-12-21 (slice [103](../103-distribution-dmg/spec.md)), diffusion publique décidée.

**Commit** : `6cb8009`

## Tâches ([tasks.md](tasks.md))

| ID | État | Note |
|----|------|------|
| T001–T020 | fait | embarquement, résolution, migration, réglages, garde d'intégrité |
| T021 | fait | opt-in `EmbeddedSemanticPackageMeasuresOptInTests` ; sauté sans variable dans `swift test` |
| T022 | fait | NOTICE : embarquement et réserve de licence |
| T023 | fait | pas de texte Apache inventé : L2 n'est pas clos |
| T024 | fait | `.app` Release, [measures.md](measures.md) M1–M6 |
| T025 | fait | ce fichier |
| T026 | fait | [07-slices-possibles.md](../../docs/05-recherche-semantique/07-slices-possibles.md) ; 044, 046 et 047 inchangées |

## Scénarios du [quickstart](quickstart.md)

| Scénario | Résultat |
|---|---|
| A. Paquet source `.vendor/semantic-msiglip-paquet-v2` | **Fait.** Présent, hors Git. `packageID` `f3355dde8fac888edce2d435f743eaa3184dfe45eba96673ee55193732aecd28`, espace `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768`. Le test opt-in l'a lu sans en changer les dates ni les tailles. |
| B. `./Scripts/run-app.sh --build` Release | **Fait.** `CULLING_CONFIGURATION=release`. L'application n'était pas lancée ; le bundle `.build/app/MediaHubCulling.app` a été remplacé sur disque, aucune instance en cours n'a été quittée. `codesign --verify --deep --strict` : pass. |
| C. Validation fonctionnelle dans l'application | **À faire par l'utilisateur.** Procédure plus bas. |
| D. Mesures | **Fait.** [measures.md](measures.md). |
| E. `swift test` | **Fait.** Détail ci-dessous. L'opt-in mesures est sauté sans `MEDIAHUB_EMBEDDED_SEMANTIC_MEASURES=1`. |
| F. Migration d'un import 042 | **Constat en lecture seule**, confirmation à l'écran **à faire**. Même `packageID` que le modèle embarqué. Bandeau attendu : copie redondante (texte plus bas). Rien n'a été supprimé. |

## Mesures

Machine : Mac17,8, Apple M5 Pro, 64 Gio, macOS 26.7.3. Détail et méthodes : [measures.md](measures.md).

| Mesure | Valeur |
|---|---|
| M1 `.app` / modèle | 750,0 Mio / 721,8 Mio |
| M2 chargement texte froid / chaud | 0,259 s / 0,018 s |
| M3 RSS avec le modèle texte chargé | 1 592 Mio (processus du test Release ; +177 Mio par rapport à l'instant d'avant le chargement) |
| M4 Core ML depuis le bundle, `codesign --deep --strict` | pass / pass |
| M5 SHA complet / cache | 0,317 s / 0,286 ms |
| M5 lancement jusqu'au cache (conteneur déjà là) | 0,556 s |
| M5 lancement suivant jusqu'à la fenêtre | 0,838 s |
| M6 build Release à froid, avec reclonage | 74,84 s |
| M6 build incrémental sans recopie / avec copie | 7,20 s / 7,35 s |
| M6 étape embed copie / reclonage | 5,42 s / 3,00 s |

Le lancement chronométré est une copie re-signée (`com.mediahub.MediaHubCulling.measure045`). Le catalogue de `com.mediahub.MediaHubCulling` n'a pas été ouvert ni modifié. La copie et son conteneur ont été retirés ensuite.

## Tests automatisés

`swift test` (debug), 2026-12-10, une fois, après les textes de l'interface :

| Suite | Exécutés | Ignorés | Échecs |
|---|---|---|---|
| MediaHubCullingTests | 972 | 17 | 0 |
| CullingMediaTests | 744 | 60 | 0 |
| CullingCoreTests | 477 | 0 | 0 |
| **Total** | **2 193** | **77** | **0** |

`swift build` debug : réussi. `EmbeddedSemanticPackageMeasuresOptInTests` est dans les 60 ignorés de CullingMediaTests (variable absente). Relancé à part, en Release, sur le bundle embarqué : pass, lecture seule.

`EmbedSemanticModelScriptTests` : une source absente fait échouer l'embarquement. `.vendor` n'a pas été retiré pour le rejouer.

## Cas réel du conteneur (lecture seule)

Dossier demandé, `~/Library/Containers/com.mediahub.MediaHubCulling/Data/Library/Application Support/MediaHubCulling/` :

- `SemanticIndex/`
- `catalog.sqlite`, `catalog.sqlite-shm`, `catalog.sqlite-wal`
- `write-backups/`

Pas de `SemanticModel/` à cet endroit. L'import 042 est le voisin, là où l'application le range (`Application Support/`, parent du catalogue) :

`Application Support/SemanticModel/f3355dde8fac888edce2d435f743eaa3184dfe45eba96673ee55193732aecd28/`

- Identifiant : `f3355dde8fac888edce2d435f743eaa3184dfe45eba96673ee55193732aecd28` (SHA-256 du manifeste texte)
- Espace : `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768` (pas un import v1)
- Pas de `user-replacement-active.json`
- Même identifiant que le modèle embarqué du `.app` Release

**Bandeau attendu au premier lancement du nouveau `.app` : même identifiant.** Texte : « Une copie du même modèle est encore sur cet ordinateur. Vous pouvez la retirer. Les photos déjà analysées sont conservées. » Il apparaît en mode Contenu et dans Réglages > Avancé. La source affichée est « Modèle fourni avec l'application ». Le bouton proposé est « Retirer la copie en double ». Ce n'est ni un identifiant différent, ni un modèle v1, ni l'absence de bandeau. Rien n'a été supprimé.

## Réserves de licence

| ID | État |
|---|---|
| BLOQUANT-L1 | Levé par l'auteur le 2026-12-21 (slice 103). La fiche du checkpoint `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6` déclare Apache-2.0, licence qui permet la redistribution, y compris commerciale, sous les conditions de sa section 4. Pas d'avis juridique extérieur. |
| BLOQUANT-L2 | Levé (slice 103). Le bundle contient `Contents/Resources/Licenses/` : texte Apache-2.0, avis de modification (conversion Core ML FP16), attribution, licences de l'app, de Pillow et des dépendances Swift. |

Usage local de ce build : oui. Diffusion publique : oui, par le DMG de la slice 103.

## Limites

| Sujet | Détail |
|---|---|
| VoiceOver | Non exercé dans une fenêtre réelle. |
| Première vérification | Mesurée sur une copie au bundle distinct (0,556 s jusqu'au cache, conteneur de mesure déjà créé). Pas dans la fenêtre de l'application habituelle, et pas sur le catalogue de l'utilisateur. |
| Fenêtre « prête à chercher » | Le lancement suivant de cette copie affiche une fenêtre en 0,838 s. Ce n'est pas l'essai « chien ». |
| Diffusion publique | Décidée le 2026-12-21 (slice 103). |
| Mémoire | 1 592 Mio est le processus de test avec le modèle texte chargé. L'application, fenêtre ouverte et modèle texte non chargé, était à 938 Mio. Pas de mesure pendant une analyse. |
| Mac 8 Gio | Non mesuré. |

## Essai manuel — à faire

1. Lancer l'application (`./Scripts/run-app.sh`, ou le `.app` Release de `.build/app/` si c'est celui qui doit être essayé).
2. Ouvrir la bibliothèque `/Users/cyril/Pictures/TestMediaHubCulling`.
3. Constater que la recherche par contenu est disponible sans import.
4. Chercher « chien ».
5. Réglages > Avancé : vérifier la source affichée (« Modèle fourni avec l'application », et le bandeau de copie redondante si l'import 042 est toujours là).
6. Ne pas toucher à « Remplacer le modèle… », sauf essai volontaire.
