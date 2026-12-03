# Recherche : décoder un HEIC pour les indicateurs déjà livrés

**Date** : 2026-12-03. Note de recherche antérieure au code. Slice close le même jour : [verification.md](verification.md). Aucun fichier HEIC n'a été créé ni téléchargé pour cette note. Aucune photothèque réelle n'a été lue.

## 1. Ce que le code fait déjà

| Besoin | Composant actuel | Constat |
|---|---|---|
| La grille liste `heic` et `heif` | `SupportedFormats` dans `Sources/CullingCore/Photo.swift` | Le catalogue les accepte. Cette slice ne change pas la découverte. |
| En-tête sans pixel | `ImageDecoder.header` | Largeur, hauteur, orientation EXIF 1–8 (5–8 échangent les dimensions), profondeur (`kCGImagePropertyDepth`, 8 si absente). `weightedPixels` multiplie par `max(1, bitDepth/8)`. Une image 16 bits pèse le double, une 32 bits le quadruple, avant le plafond de 100 000 000 déjà utilisé par la lecture. |
| Vignette orientée | `ImageDecoder.thumbnail` | `CreateThumbnailFromImageAlways`, `CreateThumbnailWithTransform`, `ShouldCacheImmediately`, grand côté demandé. Aucune option de profil ni de HDR. |
| Format d'analyse | `TechnicalIndicators.rgbBitmap` | Dessin dans un bitmap sRGB 8 bits, prémultiplié, puis composition sur blanc. Pas de second redressement. |
| Refus actuel | `TechnicalIndicators.measure(file:)` | Seuls `public.jpeg` et `public.png` passent. `public.heic` et `public.heif` tombent dans `unsupported`, sans nombre. |
| Personnes, pas les pixels | Slice 006 | ImageIO perd `mwg-rs:Name` sur un HEIC synthétique. Le seul HEIF essayé était un HEIC dont la marque `ftyp` était passée à `mif1`. Ce n'est pas une preuve de décodage pixel, ni un HEIF d'appareil. |

Le plafond « trop grande » s'applique avant le décodage, avec le poids de profondeur. Il reste.

## 2. HEIC, HEIF, et ce qui n'est pas vérifié

| Nom | Ce que cette note en dit | Vérifié ici |
|---|---|---|
| HEIC | Image fixe dont ImageIO annonce `public.heic`, en pratique une image HEVC dans un conteneur HEIF. C'est le type des photos iPhone que la grille montre déjà. | Pas un fichier d'iPhone. L'implémentation devra fabriquer une fixture temporaire, ou ignorer le test si l'encodeur manque. |
| HEIF | Famille de conteneur. `public.heif` peut être une image fixe. | **Non vérifié** sur un fichier d'appareil ou d'encodeur indépendant. La fixture adaptée de la slice 006 ne compte pas. |
| Séquence | Plusieurs images, ou type séquence. | Hors lecture. Ne pas analyser la première image comme si c'était la photo. |
| Profondeur > 8 bits | `kCGImagePropertyDepth` dans l'en-tête ImageIO. `ImageDecoder.header` met encore 8 quand la clé manque, pour le poids mémoire des autres lectures. L'admission HEIC/HEIF ne reprend pas ce défaut : clé absente → `undetermined`. | La propriété peut sous-déclarer. Elle sert de garde. Une clé absente n'est pas une profondeur de 8 bits. |
| HDR, carte de gain | Donnée auxiliaire de type carte de gain, lue sans décoder l'image entière. | Non essayée sur un fichier réel. Si elle est présente, la photo n'est pas admise au calcul. |
| AVIF | Autre codec, autre type. | Hors slice. Refus sans nombre. |
| Display P3 ou autre profil, 8 bits, sans carte de gain | Le dessin sRGB existant convertit. Les nombres existent, sous un identifiant de paramètres nouveau, et ne se comparent pas à un JPEG. | La conversion est celle de Core Graphics vers le bitmap déjà utilisé. Elle n'est pas une preuve d'équivalence avec un JPEG sRGB. |

## 3. Formules et identifiants

Formule inchangée : `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`.

Paramètres JPEG et PNG inchangés : `srgb8-white-matte-exif-long-edge-1600-area` et `srgb8-white-matte-exif-long-edge-1600-imageio`.

Nouveau, seulement pour un HEIC ou HEIF admis par la spec (image fixe, profondeur annoncée 8 bits, pas de carte de gain) :

`srgb8-white-matte-exif-long-edge-1600-imageio-heif`

Il dit : vignette ImageIO, orientation par ImageIO, grand côté 1 600, dessin sRGB 8 bits, fond blanc, puis les mêmes formules. Il ne dit pas que la source était un JPEG sRGB. Deux photos dont les identifiants diffèrent gardent l'avertissement déjà livré. On ne recalcule pas un JPEG pour le faire coincider.

Profondeur supérieure à 8 bits, ou carte de gain : aucun identifiant de paramètres, aucun nombre. Code d'échec dédié `deepColor`, distinct de `unsupported`. Texte visible sans ouvrir les détails : « Cette photo dépasse le 8 bits sRGB. Ses indicateurs ne sont pas calculés. » Pas de courbe de ton inventée. Une conversion nommée serait un autre identifiant et une autre slice.

L'invalidation déjà livrée (taille ou date, tolérance d'une seconde) ne change pas. Une nouvelle lecture explicite remplace la ligne, y compris un ancien `unsupported`.

## 4. Fixtures

- Temporaires, dans le dossier du test, supprimées à la fin. Jamais une photothèque, jamais un téléchargement.
- HEIC synthétique : pixels dessinés par le test, écrits par l'encodeur du système si il existe. Statut : « synthétique ».
- HEIF : seulement si l'encodeur produit vraiment `public.heif`. Sinon la ligne du compte rendu dit « non produit ».
- Conteneur adapté (marque changée) : autorisé comme contre-exemple documenté, jamais comme preuve.
- Orientation : si l'écriture peut poser l'étiquette EXIF, essayer au moins une orientation qui échange les côtés. Sinon le test d'orientation est ignoré par conception, pas remplacé par un JPEG.
- Profondeur et HDR : la règle s'essaie d'abord sur l'en-tête et la présence d'auxiliaire, sans prétendre qu'un fichier synthétique 8 bits est un HDR d'iPhone. Un vrai 10 bits ou une vraie carte de gain ne sont pas exigés pour clore les documents. S'ils ne peuvent pas être fabriqués, le test de politique couvre la décision, et la réserve « fichier réel non vérifié » reste.
- Fichiers d'iPhone ou d'appareil : hors tests, hors démonstration préparée. La personne peut plus tard en ouvrir un elle-même ; ce n'est pas la validation de cette slice.

## 5. Hors de cette recherche

Le calcul à la sélection est la slice 015. Les droits de sandbox, les originaux et les sidecars ne bougent pas.

## 6. Constats d'implémentation (2026-12-03)

Machine du jour, encodeur ImageIO du système. Ce ne sont pas des propriétés de tous les HEIC.

- Le HEIC synthétique est annoncé `public.heic`, profondeur 8, carte de gain non rapportée, orientation 1. Quatre nombres, identifiant `…-imageio-heif`.
- Écrire un bitmap 16 bits en demandant une profondeur 16 produit un HEIC dont l'en-tête annonce 10 bits. La lecture refuse (`deepColor`) et n'enregistre aucun nombre. Ce n'est pas un 10 bits d'appareil.
- Ajouter une carte de gain fait échouer l'écriture. Aucune carte de gain réelle n'est dans les fixtures. La politique couvre « carte présente » sans fichier.
- `public.heif` n'a pas été produit par l'encodeur. Le test est ignoré par conception.
- Un HEIC dont la marque `ftyp` est passée à `mif1` est relu `public.heif` et peut recevoir des nombres. Le compte rendu le classe comme conteneur adapté, pas comme HEIF vérifié ni comme photo d'appareil.
- Une séquence de deux images est refusée. L'étiquette d'orientation 6 est relue et échange les côtés. JPEG et PNG gardent leurs identifiants.
- Clé de profondeur absente sur un HEIC ou un HEIF : `undetermined`, aucun nombre. Seule `kCGImagePropertyDepth` est lue ; le conteneur n'est pas analysé à part. Valeur illisible, type absent sur une source complète, carte de gain non déterminée, auxiliaire inconnue ou orientation hors 1…8 : même code. Une profondeur annoncée de 8 bits avec une carte de gain « non rapportée » reste admise. « Non rapportée » ne prouve pas l'absence de HDR sur un fichier d'appareil. JPEG et PNG gardent le défaut d'en-tête déjà utilisé par leur lecture.
