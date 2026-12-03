# Sonde : conversion HEIC au-delà de 8 bits

**Date** : 2026-12-03. **Statut** : **close le 2026-12-03**. Les tests automatisés et la validation manuelle sont séparés, à la fin de ce fichier. Commit local dédié, aucun push.

La sonde initiale, ci-dessous, est synthétique. Une lecture ultérieure porte sur trois copies anonymes. Ces deux passages sont antérieurs à la clôture.

Commande de la sonde : `swift test --filter HEICAnalysisConversionExperimentTests`. 13 tests, 1 ignoré par conception, 0 échec. Au moment de cette sonde, la passe complète n'avait pas été relancée et `./Scripts/run-app.sh` n'avait pas été lancé.

## Système

Comportement **testé** : macOS 26.7.3, build 25G342, Darwin 25.6.0. La branche où la clé de luminance est absente n'a pas été exécutée.

Compatibilité **documentée**, distincte de ce passage :

| Symbole | Disponibilité | Source |
| --- | --- | --- |
| `kCGImageSourceDecodeRequest`, `kCGImageSourceDecodeToSDR` | macOS 14.0+ | [DecodeToSDR](https://developer.apple.com/documentation/imageio/kcgimagesourcedecodetosdr), [DecodeRequest](https://developer.apple.com/documentation/imageio/kcgimagesourcedecoderequest) |
| `kCGImageSourceShouldAllowFloat` | macOS 10.4+, défaut faux | [ShouldAllowFloat](https://developer.apple.com/documentation/imageio/kcgimagesourceshouldallowfloat) |
| `CGImageSourceGetPrimaryImageIndex` | macOS 10.14+ ; index primaire HEIF, sinon 0 | [GetPrimaryImageIndex](https://developer.apple.com/documentation/imageio/cgimagesourcegetprimaryimageindex(_:)) |
| `kCGImageAuxiliaryDataTypeHDRGainMap` | macOS 11.0+ | [HDRGainMap](https://developer.apple.com/documentation/imageio/kcgimageauxiliarydatatypehdrgainmap) |
| `kCGImageSourceGenerateImageSpecificLumaScaling` | macOS 15.0+ ; défaut vrai ; fonction de mappage de tons à partir de la carte de gain | en-tête `CGImageSource.h` du SDK MacOSX27.2, `IMAGEIO_AVAILABLE_STARTING(15.0, 18.0, 18.0, 11.0)`. La page developer.apple.com n'a pas répondu |
| `kCGImageAuxiliaryDataTypeISOGainMap` | macOS 15.0+ | même en-tête |
| `CGColorSpaceUsesITUR_2100TF` | macOS 11.0+ | `CGColorSpace.h` |
| `CGColorSpaceIsPQBased`, `CGColorSpaceIsHLGBased` | macOS 12.0+ | `CGColorSpace.h` |
| `CGColorSpace.isWideGamutRGB` | macOS 10.12+ | `CGColorSpace.h` |

Non utilisés, et absents du fichier de sonde : `kCIImageExpandToHDR` (macOS 14), `kCIImageToneMapHDRtoSDR` (macOS 11), `CIImage.imageByApplyingGainMap` et `CIToneMapHeadroom` (macOS 15), `CISystemToneMap` (macOS 26).

La cible de compilation reste macOS 14. Ce n'est pas une exécution sur macOS 14.

## Dictionnaire demandé

Sur cette machine, `ParameterIdentity.value` est `srgb8-white-matte-exif-long-edge-1600-imageio-decode-to-sdr-heif-v1-luma-off`.

- `kCGImageSourceDecodeRequest` = `kCGImageSourceDecodeToSDR`
- `kCGImageSourceShouldAllowFloat` = faux
- `kCGImageSourceGenerateImageSpecificLumaScaling` = faux
- vignette : cache immédiat, création toujours, transformation d'orientation, grand côté 1600
- index décodé : `CGImageSourceGetPrimaryImageIndex`
- `gainMapApplied` = faux, comme demande
- formule inchangée : `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`
- spécimen : « synthétique »
- `devicePhotoVerified` reste faux

Demande et observation ne se confondent pas. `gainMapApplied` faux signifie que le code ne demande pas d'appliquer une carte. Aucune carte n'a été écrite, donc ce passage ne démontre pas qu'une carte n'a pas été appliquée.

## Ce que les fichiers ont montré

Tous les fichiers sont des écritures ImageIO temporaires, supprimées avec le test. Aucune photo personnelle.

**10 bits, sRGB.** Une écriture demandée en 16 bits revient avec une profondeur annoncée de 10. Le décodage déjà livré et la demande SDR donnent le même bitmap : 10 bits par composante, pas de flottant, sRGB, pas Rec. 2100. La demande SDR ne produit pas ici un bitmap 8 bits. Aucun nombre.

**HDR.** Trois écritures, PQ 16 bits, HLG 16 bits, PQ flottant, repartent avec une profondeur annoncée de 10 et sans carte de gain rapportée.

- Décodage déjà livré : 10 bits, Rec. 2100, PQ ou HLG selon le fichier, grand gamut. Bitmap refusé.
- Demande SDR : 8 bits, pas de flottant, pas Rec. 2100, `kCGColorSpaceDisplayP3`, grand gamut. Bitmap accepté.
- Deux passages donnent les mêmes quatre nombres. Ils décrivent ce bitmap 8 bits, pas le bitmap Rec. 2100 du décodage par défaut.

PQ, deux passages : variance 1140.363636, moyenne 0.376471, sombres 0, clairs 0, 32×24. HLG : variance 1130.618182, moyenne 0.376644, sombres 0, clairs 0, 32×24. Le PQ flottant recoupe le PQ entier. Ces chiffres restent ici.

Une image PQ tenue en mémoire, qui n'est pas un fichier, est reconnue Rec. 2100 et refusée. Une écriture Display P3 8 bits est un grand gamut, pas une plage HDR ; l'admission déjà livrée la garde, et la sonde ne la décode pas. Une profondeur annoncée de 10 sur le fichier sRGB n'est pas appelée HDR.

**Carte de gain.** L'écriture déjà connue de la slice 014, une charge HDR auxiliaire de 64 octets, et la charge ISO sur macOS 15 n'ont produit aucune carte lisible. La classe reste fermée. Aucun nombre. La persistance auxiliaire après décodage n'a pas été observée.

**Informations indéterminées.** La politique, sans fichier, tient : une clé de profondeur absente n'est pas 8 ; une carte indéterminée ou une orientation illisible ne donnent pas de nombres. L'encodeur n'a pas produit ces fichiers : une écriture sans clé ressort à 8, une profondeur texte ressort à 8, l'orientation 99 ne s'écrit pas. Une séquence de deux images a été écrite : index primaire 0, aucun décodage, octets inchangés.

**Orientation.** Étiquette 6 sur 64×32. Le chemin 8 bits déjà livré donne une source 32×64, une seule fois, et garde l'identifiant HEIC 8 bits. La vignette v1 du fichier annoncé à 10 bits fait le même échange, reste à 10 bits, et ne produit pas de nombres.

**Erreurs.** Fichier absent, préfixe tronqué, fichier vide, TIFF : aucun nombre. Les octets du préfixe tronqué sont inchangés.

**Régression.** JPEG et PNG 80×48 gardent `srgb8-white-matte-exif-long-edge-1600-area`. Le HEIC 8 bits garde `srgb8-white-matte-exif-long-edge-1600-imageio-heif`, index primaire 0, sans demande SDR et sans décodage v1. Deux lectures déjà livrées restent égales. Octets inchangés.

**Temps et mémoire.** Images plates, une machine. Le plafond d'image entière existant est 8 000 000 pixels pondérés. Au-dessus, aucun bitmap entier n'est créé. Le poids 10 bits reste celui de 8 bits.

| Fichier | Octets | Pixels pondérés | Encodage | Plein refusé | Vignette SDR | Lecture déjà livrée | Résident vignette | Empreinte vignette |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
| 6000×4000, 8 bits | 15 421 | 24 000 000 | 0,096 s | 0,001 s | 0,082 s | 0,628 s | 133,1 → 135,0 Mo | 273,5 → 283,9 Mo |
| 8000×6000, 8 bits | 25 100 | 48 000 000 | 0,158 s | 0,001 s | 0,133 s | 0,739 s | 329,0 → 334,2 Mo | 469,4 → 482,5 Mo |
| 6000×4000, demandé 16, relu 10 | 16 007 | 24 000 000 | 0,116 s | 0,001 s | 0,087 s | non appelée | 336,5 → 347,3 Mo | 308,8 → 451,9 Mo |

La vignette 10 bits reste 1600×1066, 10 bits, sRGB, refusée. Résident et empreinte sont deux mesures ; l'empreinte peut compter des pages qui ne sont pas l'image retenue. Aucun seuil produit n'est fixé ici. Aucun fichier au-dessus de 100 000 000 pixels pondérés n'a été écrit. La formule du plafond a été vérifiée, y compris l'échange d'orientation qui le franchit.

**Invalidation.** En mémoire, sans écriture : un écart de taille ou une date décalée d'une seconde masque les nombres. L'identifiant v1 n'est pas dans les identifiants HEIC admis. Aucune ligne n'est enregistrée.

## Dix critères

| # | Critère | Statut | Justification |
| --- | --- | --- | --- |
| 1 | Deux passages, quatre mêmes nombres, sur une fixture synthétique acceptée | réussi | Fichiers PQ et HLG, après demande SDR. Égalité des deux sorties. Le HEIC sRGB annoncé à 10 bits n'est pas accepté |
| 2 | Bitmap avant le dessin : 8 bits, pas de flottant, pas Rec. 2100 | réussi | Vignette et image primaire des fichiers PQ et HLG demandés en SDR. Le bitmap sRGB 10 bits ne passe pas, et aucun nombre n'en sort |
| 3 | Octets identiques après la sonde | réussi | Empreinte avant et après sur les fichiers sondés, y compris le préfixe tronqué |
| 4 | Carte encore auxiliaire après le décodage SDR, sinon classe fermée | non vérifié | Aucune carte lisible écrite. Classe fermée, aucun nombre. La persistance auxiliaire n'a pas été vue. L'application d'une carte n'est pas démontrée |
| 5 | Profondeur supérieure à 8 bits qui rate le critère 2 : aucun nombre. Le constat d'encodeur de la slice 014 ne suffit pas | réussi | HEIC sRGB relu à 10 bits, décodage déjà livré et demande SDR identiques, 10 bits. Aucun nombre |
| 6 | JPEG, PNG, HEIC 8 bits déjà admis inchangés | réussi | Identifiants déjà livrés, deux lectures égales, sonde sans décodage |
| 7 | Une orientation qui échange les côtés le fait une fois | réussi | Étiquette 6, 64×32 vers 32×64, chemin 8 bits et vignette v1. L'orientation 99 n'a pas été écrite |
| 8 | Plafond de 100 000 000 pixels pondérés avant décodage, poids existant | réussi | Formule vérifiée, poids 10 bits égal au poids 8 bits. Images 24 et 48 Mpx : image entière refusée avant création, 0,001 s, résident stable. Aucun fichier au-dessus de 100 000 000 n'a été écrit |
| 9 | Taille ou date qui ne correspond plus : nombres masqués | réussi | Règle déjà livrée, en mémoire. Aucune ligne v1 enregistrée |
| 10 | Le compte rendu dit « synthétique » et ne présente pas un HEIC ou un HEIF d'appareil comme vérifié | réussi | Ce document. `devicePhotoVerified` reste faux |

## Recommandation de la sonde synthétique

Ne pas intégrer. Ne pas commencer T005, T006, T008, les messages, ni l'interface.

La demande SDR change le bitmap des fichiers PQ et HLG synthétiques, de Rec. 2100 10 bits vers Display P3 8 bits, et les nombres de ces bitmaps sont stables. Elle ne change pas le HEIC sRGB annoncé à 10 bits. La carte de gain n'existe pas dans cette sonde. Ces deux manques ferment les nombres.

## Dossier désigné

Périmètre : le dossier désigné par l'utilisateur, sans autre bibliothèque. Aucun lien symbolique rencontré, aucun chemin hors de ce dossier, aucun catalogue ouvert, application non lancée. Les sondes ont été faites sur des copies, dans un dossier temporaire privé, puis les copies ont été supprimées.

Sur 3 208 fichiers d'extension `heic`, 3 159 sont du type décodé `public.heic`. Les 49 autres sont du type décodé `public.jpeg` : la règle actuelle les classe avec les JPEG. Ils n'ont pas été copiés et ne sont pas le refus HEIC.

Parmi les 3 159 : 16 déjà admis, 3 026 refusés pour une carte de gain alors que la profondeur annoncée est 8, 1 refusé avec profondeur annoncée 10 et carte de gain, 116 refusés parce que le fichier ne contient pas une seule image. Aucun cas indéterminé n'est apparu. Trois copies couvrent ces trois refus. Les nombres éventuellement calculables ne sont pas inscrits ici et ne valident pas une qualité photographique.

| Identifiant | Cause du refus | Conversion | Limite restante | Recommandation minimale |
| --- | --- | --- | --- | --- |
| H1, un des 3 026 | `deepColor`, carte détectée avant la profondeur. Phrase affichée : la photo dépasse le 8 bits sRGB. La profondeur annoncée est 8. L'en-tête des 3 026 a cette même cause ; un seul a été décodé | Sur cette copie, la vignette actuelle est déjà recevable par le dessin existant. La sonde ne produit pas de nombres : une carte est présente | La demande SDR ne change pas les propriétés observées de cette copie. L'option de luminance non plus. L'application de la carte reste indéterminée. Les 3 025 autres n'ont pas été décodés | Ne pas ouvrir la classe. Une comparaison de pixels, sur copie, serait le minimum pour séparer une carte utilisée d'une carte seulement présente |
| H2, le seul fichier annoncé à 10 bits | `deepColor`. Carte ISO détectée, et profondeur 10. Le bitmap décodé est à 16 bits | Non, avec cette demande. Le décodage actuel et la demande SDR restent en 16 bits, Display P3, hors Rec. 2100 | Image entière observée, sous le plafond de 8 000 000. La charge de la carte n'est pas dans la clé de données. L'application reste indéterminée | Laisser ce fichier sans nombres. La demande SDR ne fournit pas le bitmap d'analyse |
| H3, un des 116 fichiers à plusieurs images | `unsupported`, parce que le conteneur a 2 images. Phrase affichée : format non pris en charge. Profondeur 8, carte non rapportée | Les deux index, en décodage actuel et en demande SDR, sont en 8 bits sRGB et recevables par le dessin. La règle s'arrête avant | Un seul fichier de cette classe a eu son second index lu. Les deux images n'ont pas été comparées. Le rôle du second index est indéterminé. Les 115 autres n'ont pas été copiés | Ne pas admettre la classe. Si elle doit l'être plus tard, nommer l'index primaire et laisser le second index hors des nombres tant que son rôle est inconnu |

### H1

`public.heic`, une image, index primaire 0, source complète. Stocké 5712×4284, étiquette 6, 24 470 208 pixels pondérés. Modèle RGB, profil Display P3, drapeau d'image primaire vrai. La liste d'auxiliaires est absente de l'en-tête. La copie HDR et la copie ISO renvoient chacune un dictionnaire de 2856×2142, 6 854 400 octets. Ce n'est ni une absence, ni un échec de lecture, ni l'état « non rapportée ».

Vignette actuelle et vignette demandée en SDR : 8 bits, pas de flottant, pas Rec. 2100, Display P3, grand gamut, 1200×1600. L'étiquette 6 n'échange les côtés qu'une fois. La porte du dessin existant est ouverte. `measure` ne l'atteint pas. L'image entière n'est pas décodée : le poids dépasse 8 000 000. Après la demande, l'auxiliaire reste lisible. Les propriétés avec luminance demandée vraie ou fausse sont les mêmes : cela ne démontre pas que la carte a été ignorée.

### H2

`public.heic`, une image, index primaire 0, source complète. Stocké 2100×1576, étiquette 1, 3 309 600 pixels pondérés. Profil Display P3, alpha présent. Liste d'auxiliaires absente. Copie HDR : `nil`. Copie ISO : dictionnaire 2100×1576, sans clé de données et sans espace de couleur. La source complète et le dictionnaire ISO ne permettent pas d'appeler le `nil` HDR un échec de lecture. Les pixels de la carte n'ont pas été lus.

Vignette et image entière, décodage actuel comme demande SDR : 16 bits, pas de flottant, pas Rec. 2100, Display P3. La porte existante refuse avant le dessin. L'auxiliaire reste lisible. Les deux demandes de luminance donnent les mêmes propriétés.

### H3

`public.heic`, index primaire 0, source complète. La copie relue confirme deux images de 1858×4032, profondeur 8, étiquette 1, profil sRGB, sans type de groupe. L'index 0 porte le drapeau primaire. L'index 1 ne le porte pas. Liste absente, copie HDR `nil`, copie ISO `nil` : l'état du code est « non rapportée ». Ce `nil`, avec une liste lisible et une source complète, n'est pas un échec de lecture ; il ne prouve pas non plus l'absence de toute carte hors des types demandés.

Décodage actuel et demande SDR, vignette et image entière, pour les deux index : 8 bits, sRGB, pas un grand gamut, bitmap recevable. Les propriétés ne montrent pas d'effet de la demande SDR. `measure` renvoie `unsupported` avant ce dessin.

### Intégrité

Pour chaque source, avant et après les sondes : empreinte SHA-256 en flux, taille, date de modification, attributs étendus. Tout coïncide. Les sidecars d'extensions `xmp`, `aae`, `thm`, `exif` et `dop` ont été cherchés à côté du fichier : aucun pour ces copies, aucun créé. Les originaux n'ont pas été modifiés. Une recherche des noms temporaires, après coup, ne trouve plus rien.

## Recommandation après ce dossier

Ce constat précède le rendu r2, plus bas. Il ne décide plus à lui seul de la suite.

## Rendu r2

Objectif ajusté : les indicateurs décrivent une image d'analyse SDR sRGB en 8 bits, explicitement définie. Ils ne certifient pas qu'une carte de gain est absente du décodage. Sa seule présence n'est pas une interdiction. Sa persistance après le décodage ne prouve pas non plus qu'elle a servi.

Les trois fichiers sont les mêmes signatures que ci-dessus, reprises sur de nouvelles copies. Trente-sept en-têtes ont suffi à les retrouver, sans nouveau recensement et sans généraliser une copie à sa classe. H2 est le seul fichier de 2100×1576, et son en-tête confirme la profondeur 10. Les copies ont encore été supprimées.

Chaîne retenue, non branchée :

1. Index primaire documenté, `CGImageSourceGetPrimaryImageIndex`.
2. Refus avant décodage au-dessus de 100 000 000 pixels pondérés. L'image entière n'est pas demandée.
3. Vignette ImageIO, grand côté 1 600, orientation par `CreateThumbnailWithTransform`, flottants refusés, demande `DecodeToSDR`, et `GenerateImageSpecificLumaScaling` demandé vrai. Cette dernière clé est le traitement de plage documenté : une fonction globale de tons fondée sur la carte. La demander ne prouve pas qu'elle a été appliquée.
4. Le bitmap ImageIO doit être en 8 bits, sans flottant et hors Rec. 2100. Sinon aucun nombre.
5. Un seul dessin Core Graphics, sRGB 8 bits, fond blanc, sans second redressement. La formule déjà livrée lit seulement ce tampon.

Identifiant proposé, pour cette machine : `srgb8-white-matte-exif-long-edge-1600-imageio-thumb-decode-to-sdr-luma-on-cg-srgb8-heif-r2-macos-26.7.3`.

Le système observé est macOS 26.7.3, build 25G342. Deux passages identiques sur cette machine ne sont pas une équivalence avec une autre version, ni avec une autre machine de la même version : cette comparaison n'a pas été faite. Le build n'est pas dans l'identifiant ; un autre build n'a pas été comparé. La branche sans clé de luminance, documentée pour macOS 14, n'a pas été exécutée.

| Copie | Ce qui est analysable | Garantie observée | Limite |
| --- | --- | --- | --- |
| H1 | Oui, sur ce rendu. Vignette 1200×1600, source 8 bits Display P3, tampon sRGB 8 bits. Image entière non décodée | Deux passages : aucun pixel différent, quatre nombres identiques. 578 ms pour les deux. L'étiquette 6 n'est appliquée qu'une fois | Les demandes SDR, luminance vraie, luminance fausse, luminance omise et vignette actuelle donnent le même tampon. L'effet de ces options n'est pas visible sur cette copie. L'auxiliaire reste lisible : cela ne dit pas s'il a servi. Headroom Core Image : SDR |
| H2 | Non dans cette livraison | La vignette demandée reste en 16 bits, Display P3, hors Rec. 2100, 1600×1200. La porte se ferme avant le dessin. Aucun nombre | Le headroom Core Image se lit SDR. Cela ne transforme pas un bitmap 16 bits en image d'analyse 8 bits |
| H3 | Non | L'API donne l'index primaire 0. Le drapeau primaire est vrai sur l'index 0 et absent sur l'index 1. Aucun groupe, donc ni paire stéréo ni image alternative documentée | Les deux vignettes font 738×1600. 1 180 799 pixels sur 1 180 800 diffèrent, écart maximal 163. Le rôle du second index n'est pas établi. Ce n'est pas appelé une séquence |

Les bras Core Image ne sont pas la chaîne retenue. Ils ajoutent un rendu sRGB avant le dessin, et `CISystemToneMap` n'existe qu'à partir de macOS 26. Sur H1, par rapport au tampon r2 : le tone map système demandé en plage standard et headroom d'affichage 1 diffère de 244 998 pixels, d'un niveau au plus ; l'option `toneMapHDRtoSDR` et l'application demandée de la carte avec headroom 1 diffèrent chacune de 245 056 pixels, d'un niveau au plus. L'en-tête de l'option `toneMapHDRtoSDR` la limite aux espaces HDR. L'en-tête de l'application de carte dit qu'une carte sans les métadonnées nécessaires rend l'image inchangée. Ces écarts d'un niveau ne séparent pas cet effet d'un second passage couleur. `CIToneMapHeadroom` n'a pas été lancé : le headroom lu vaut déjà 1. Le symbole `CISystemToneMap` est présent dans le SDK macOS 27.2 ; il n'était pas dans la chaîne.

### Intégrité du rendu r2

Mêmes contrôles que ci-dessus : empreinte SHA-256 en flux, taille, date de modification, attributs étendus, avant et après. Identiques pour les trois sources. Aucun sidecar `xmp`, `aae`, `thm`, `exif` ou `dop`. Copies supprimées. Recherche finale des dossiers temporaires : rien. Catalogue non ouvert. Application non lancée.

## Recommandation après le rendu r2

Recommandation de ce moment-là, avant l'intégration ensuite validée. Elle ne décrit plus l'état clos.

Ne pas intégrer. Pas de migration, pas d'interface, pas de commit.

H1, cette copie seulement, peut recevoir les quatre nombres sur le tampon r2. Ils décrivent ce tampon, pas une scène HDR, et ils ne valident pas une qualité photographique. Ils ne sont pas inscrits au catalogue. La carte reste un fait séparé : le détail dit qu'elle est présente et que l'usage interne n'est pas établi.

H2 reste hors de cette livraison. Le message nomme la profondeur et le bitmap 16 bits, pas la carte comme unique cause.

H3 reste hors de cette livraison. Le message dit que le conteneur a plusieurs images et que leur rôle n'est pas établi. Il ne dit pas que le format est inconnu, ni que c'est une séquence. L'index primaire documenté est 0, mais les deux images ne sont pas interchangeables. Un seul fichier ne suffit pas à admettre le cas.

## Intégration bornée

Le 2026-12-03, la voie r2 est entrée dans l'application. L'admission regarde le type décodé, le nombre d'images, la profondeur, la carte et l'orientation, puis le bitmap obtenu. Elle ne reconnaît pas un fichier à sa ressemblance avec H1. Le diagnostic des copies anonymes ne valide pas les autres fichiers du dossier observé.

La chaîne demandée, le dessin sRGB 8 bits et la formule sont ceux du rendu r2. L'identifiant de production, sur cette machine, est `srgb8-white-matte-exif-long-edge-1600-imageio-thumb-decode-to-sdr-luma-on-cg-srgb8-heif-r2-macos-26.7.3`. JPEG, PNG et HEIC déjà admis gardent leurs identifiants et ne reçoivent pas cette demande. Une version absente de `AnalysisRenderPolicy` refuse avant le décodage. La liste essayée contient seulement macOS 26.7.3. macOS 14 n'a pas été exécuté.

Une carte présente ne refuse plus à elle seule. Le détail d'une lecture aboutie dit que les nombres décrivent l'image d'analyse SDR, et qu'ils n'établissent pas si la carte a participé. Il n'affirme pas que la carte est présente : ce fait n'est pas stocké.

H2, si son bitmap reste hors des conditions, reste sans nombre. Le message nomme la profondeur annoncée et le bitmap. H3 reçoit « Conteneur à plusieurs images non pris en charge pour cette analyse. » Ce n'est pas appelé une séquence.

Un ancien code `deepColor` du même instantané est retenté une fois. Le nouveau code n'est plus `deepColor`, donc la sélection ne boucle pas. La ligne de cette photo est remplacée après la tentative. Les autres lignes restent. Il n'y a pas d'historique séparé à effacer.

Aucune nouvelle campagne de sondes. Aucune photothèque parcourue par l'assistant. Les essais automatisés sont au paragraphe suivant.

## Clôture

### Tests automatisés

Passe complète déjà verte avant ces textes de clôture (`swift test`, 2026-12-03) : **1 296 tests** (`MediaHubCullingTests` 553, `CullingMediaTests` 439, `CullingCoreTests` 304), **41 ignorés par conception**, **0 échec**. Pas de campagne de mutations. Cette passe n'a pas été relancée pour la clôture documentaire.

Compilation isolée de clôture : `./Scripts/run-app.sh --isolated`, réussie, **non lancée**. Conteneur `.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test`. La copie habituelle `.build/app/MediaHubCulling.app` n'est pas remplacée par cette commande. Rien dans `/Applications`.

### Validation manuelle

**Réalisée par l'utilisateur le 2026-12-03.** Elle est séparée des tests ci-dessus. Elle ne les remplace pas et ne compte pas dans leurs totaux. Le constat, tel qu'il l'a énoncé : les trois contrôles manuels passent. Les HEIC auparavant refusés affichent maintenant les indicateurs.

Ce constat ne donne pas un nombre de fichiers, ni un nombre de variantes. Il ne nomme pas les photos.

### Limites maintenues

Les résultats décrivent un rendu SDR d'analyse. Ils ne prouvent pas si une carte de gain a participé. Les bitmaps inéligibles et les conteneurs à plusieurs images restent refusés. La nouvelle voie est actuellement limitée à macOS 26.7.3. macOS 14 n'a pas été exécuté. Deux passages identiques sur cette machine ne sont pas une équivalence avec une autre version.

### Suivi

La restriction à la version exacte macOS 26.7.3 nécessitera une politique d'extension avant diffusion ou mise à niveau du système. Ce chantier n'est pas traité dans cette clôture.

