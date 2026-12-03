# Vérification : indicateurs HEIC

**Date** : 2026-12-03. **Statut** : **close le 2026-12-03**. Tests automatisés au § 3. **Validation manuelle de l'utilisateur le 2026-12-03** au § 5, à distinguer des tests. Elle ne les remplace pas et ne compte pas dans leurs totaux. Commit local dédié, aucun push. La slice 015 n'est pas commencée.

Même formule que la slice 013 : `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`. JPEG et PNG gardent `srgb8-white-matte-exif-long-edge-1600-area` et `srgb8-white-matte-exif-long-edge-1600-imageio`. Un HEIC ou HEIF fixe admis reçoit `srgb8-white-matte-exif-long-edge-1600-imageio-heif`. Les nombres ne sont pas présentés comme comparables : l'avertissement déjà livré s'affiche quand les identifiants diffèrent.

## 1. Ce qui a changé

| Fichier | Changement |
|---|---|
| `Sources/CullingMedia/TechnicalAdmission.swift` | politique sans fichier : type décodé, nombre d'images, profondeur, carte de gain, orientation |
| `Sources/CullingMedia/TechnicalIndicators.swift` | `measure(file:)` admet le HEIC/HEIF fixe après cette politique, le plafond déjà utilisé et le dessin sRGB 8 bits |
| `Sources/CullingMedia/TechnicalJob.swift` | textes `deepColor` et `undetermined`, mention « pas un JPEG sRGB » dans les détails |
| `Sources/MediaHubCulling/TechnicalReadingSession.swift` | la comparaison réutilise la même règle d'identifiants |
| `Tests/Support/HEICIndicatorFixtures.swift`, `Scripts/demo-heic-indicators.sh` | fixtures temporaires et dossier de démonstration |
| `Scripts/run-app.sh`, `Tests/CullingMediaTests/RunAppScriptTests.swift`, `README.md` | parcours habituel unique : `./Scripts/run-app.sh` reconstruit `.build/app/MediaHubCulling.app`, garde l'identifiant `com.mediahub.MediaHubCulling`, la signature déjà portée et le catalogue de ce conteneur. `--isolated` reconstruit `.build/app-test` sans lancer. Aucune variable ne change la copie |
| `.gitignore` | `DerivedData/` ignoré |

Pas de migration. `deepColor` et `undetermined` sont des valeurs de `error_code`. Aucun droit de sandbox modifié. Aucune photo personnelle, aucune bibliothèque réelle, aucun fichier d'iPhone.

## 2. Avant les nombres

Le type vient de `CGImageSourceGetType`, pas de l'extension. La profondeur HEIC/HEIF vient de `kCGImagePropertyDepth` seule. Une clé absente, une valeur illisible, un type absent sur une source complète, une carte de gain non déterminée, une auxiliaire inconnue ou une orientation hors 1…8 donnent `undetermined` et aucun nombre. Une clé absente n'est pas lue comme 8 bits. Une profondeur supérieure à 8, ou une carte de gain détectée, donne `deepColor` et aucun nombre. Une carte de gain « non rapportée » reste distincte d'une absence de HDR prouvée : elle n'admet la photo que si la profondeur annoncée est 8 bits, et elle ne prouve rien sur un fichier d'appareil. Le plafond de 100 000 000 pixels pondérés reste avant la vignette. Le dessin sRGB 8 bits est celui déjà utilisé ; il n'est appelé qu'après ces contrôles. JPEG et PNG ne passent pas par ce nouveau refus : leur en-tête conserve le défaut déjà utilisé quand la clé manque.

## 2 bis. Correction : clé de profondeur absente

Le 2026-12-03, avant clôture. Une clé `kCGImagePropertyDepth` absente sur un HEIC ou un HEIF donne `undetermined` et aucun nombre. `ImageDecoder.header` conserve son défaut de 8 bits pour les autres lectures ; l'admission HEIC ne l'utilise pas. La carte de gain « non rapportée » reste un état distinct d'une absence de HDR prouvée.

## 3. Tests automatisés

**Tests ciblés**, puis **une passe complète** (`swift test`, 2026-12-03, avant la correction de la clé absente) : **1 265 tests** (`MediaHubCullingTests` 544, `CullingMediaTests` 417, `CullingCoreTests` 304), **39 ignorés par conception**, **0 échec**. Cette passe complète n'a pas été relancée après la correction.

Correction, le même jour : `swift test --filter 'TechnicalAdmissionTests|HEICIndicatorTests'`. **22 tests**, **2 ignorés par conception**, **0 échec**. `testAMissingDepthKeyOnHeicOrHeifIsUndeterminedAndStoresNoAdmission` passe. `testAFileWhoseDepthKeyIsAbsentStoresNoIndicators` est ignoré : l'encodeur du système inscrit une profondeur, donc ce fichier temporaire ne couvre pas une clé absente. `testEncoderHEIFIsOnlyVerifiedWhenTheDecoderSaysSo` reste ignoré. `testJpegAndPngKeepTheExistingIdentifiers` passe.

La slice en ajoute 21 : 7 de politique sans fichier, 13 sur fixtures temporaires (1 ignoré : l'encodeur n'a pas produit de `public.heif`), 1 export ignoré sans `CULLING_EXPORT_HEIC`. Pas de campagne de mutations. `HEICIndicatorTests` vérifie que la décision enregistrée reste identique et que les octets du HEIC ne changent pas.

Clôture documentaire du 2026-12-03 : aucune passe relancée. Les résultats ci-dessus restent ceux déjà obtenus.

Compilation de `.build/app-test/MediaHubCulling.app` : réussie. Identifiant `com.mediahub.MediaHubCulling.test`. Signature de développement, non lancée, rien dans `/Applications`. Le binaire contient l'identifiant HEIF, la formule inchangée, la phrase de limite et « Ce n'est pas un JPEG sRGB ».

## 4. Ce que les fixtures ont réellement produit

Machine du 2026-12-03. Rien de ceci n'est une photo d'iPhone ou d'appareil.

| Fixture | Constat |
|---|---|
| HEIC synthétique | `public.heic`, 8 bits, carte de gain non rapportée, orientation 1. Quatre nombres. |
| Orientation 6 | étiquette relue, côtés échangés, pas de second redressement |
| Profondeur | un bitmap 16 bits demandé avec une profondeur 16 est relu **10 bits** et refusé sans nombre. Ce n'est pas un 10 bits d'appareil |
| Carte de gain | l'écriture a échoué. Aucune carte réelle. La politique couvre le cas « présente » |
| HEIF d'encodeur | non produit. Test ignoré. Le HEIC synthétique ne le remplace pas |
| Conteneur adapté (`ftyp` → `mif1`) | ImageIO l'annonce `public.heif` et peut calculer. Le compte rendu dit que ce n'est pas un HEIF vérifié |
| Séquence, TIFF, fichier tronqué, extension trompeuse | refus ou erreur, sans nombre. Le type décodé l'emporte sur l'extension |
| JPEG et PNG | identifiants et formule de la slice 013 |

Dossier de démonstration écrit : `/tmp/culling-014-demo` (`ordinaire.heic`, `plat.jpg`, `limite.heic`). Contrôle 3 : `limite.heic`.

## 5. Validation manuelle

**Réalisée par l'utilisateur le 2026-12-03.** Elle est séparée des tests du § 3. Un seul constat, tel qu'il l'a énoncé :

- la lecture des indicateurs HEIC fonctionne après lancement avec `./Scripts/run-app.sh`.

Ce constat ne dit pas que toutes les variantes HEIC, le HDR, ni les profondeurs indéterminées ont été essayés. Les trois contrôles synthétiques de [quickstart.md](quickstart.md) ne sont pas présentés comme exécutés. L'invalidation après remplacement reste un test automatisé. La copie `.build/app-test` n'est pas ce parcours.

## 6. Réserves

Couleur à l'écran, VoiceOver, photothèque réelle, HEIF d'appareil, carte de gain réelle, 10 bits réel (la fixture n'annonce que ce qu'ImageIO a inscrit). Un `nil` de carte de gain sur une source complète est « non rapportée », pas une preuve d'absence sur un fichier d'appareil. Les variantes HEIC, le HDR et les profondeurs indéterminées ne sont pas couverts par la validation du § 5. La slice 015 n'est pas commencée.
