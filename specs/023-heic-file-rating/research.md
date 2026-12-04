# Recherche — 023 écrire la note dans un HEIC

**Date** : 2026-12-04. Préparation seulement. Aucun HEIC n'est relu, copié, ni écrit pour ce document. Les chiffres ci-dessous sont ceux déjà consignés.

## Décision

La voie qui modifierait la note d'un HEIC en laissant les données d'image compressées inchangées est **inconnue**. Aucune classe n'est prise en charge. HEIC simple, HDR ou carte de gain, profondeur au-delà de 8 bits, et plusieurs images ou HEIF restent refusés. La note locale reste. Aucun sidecar.

Cette inconnue n'empêche pas la préparation. Elle est le point de départ du jalon expérimental.

## Ce que les slices précédentes ont réellement montré

| Slice | Ce qui a été fait | Ce que cela ne prouve pas |
| --- | --- | --- |
| 014 | Les indicateurs. Un HEIC admis est dessiné en sRGB 8 bits. Les tests de lecture laissent les octets du fichier inchangés. | Une réécriture du conteneur. Le dessin est une conversion d'affichage. |
| 016 | Une conversion SDR pour des bitmaps d'analyse. Sur les fichiers fabriqués en PQ ou HLG, la demande `kCGImageSourceDecodeToSDR` passe d'un Rec.2100 annoncé 10 bits à un Display P3 8 bits. La recommandation écrite est de ne pas intégrer. | Une édition de conteneur. La conversion change la représentation décodée. `gainMapApplied = false` dit que le code n'a pas demandé d'appliquer une carte. Cela ne dit pas qu'aucune carte n'a été appliquée. |
| 019, section 7 | `CGImageDestinationCopyImageSource` avec fusion, sur un HEIC fabriqué de 8×8. La note 5 est relue, un mot-clé simple aussi. Les pixels décodés sont identiques. Le fichier passe de 553 à 1 033 octets. Ce fichier n'avait ni carte de gain ni seconde image. `CGImageDestinationAddImageFromSource` change les pixels et ne relit pas la note. | La conservation des données compressées. Des pixels décodés identiques n'empêchent pas le conteneur d'être réécrit. Le HDR n'était pas dans l'échantillon. |
| 021 | Le JPEG pris en charge est écrit. Le HEIC est `formatRefused`. Le chemin qui relit la note réécrit le conteneur, et l'essai frais n'avait pas d'image auxiliaire. Pas de sidecar à la place. | Une voie HEIC. Un seul SOS d'un JPEG n'est pas une validation HDR. |
| 022 | Après une autorisation, changer les étoiles écrit un JPEG pris en charge. Le HEIC reste local et la ligne dit que le format est refusé. La file, le signet d'écriture, la sauvegarde et la restauration existent pour ce JPEG. | Une réutilisation de cette file pour le HEIC. Les cinq contrôles manuels du 2026-12-04 ne portent pas sur un HEIC. |

Les comptages déjà écrits dans la 016, sur un dossier désigné, ne sont pas refaits ici : 3 208 fichiers `.heic`, dont 3 159 annoncés `public.heic`. Parmi ceux-là, 3 026 refusés pour une carte de gain alors que la profondeur annoncée est 8, 1 refusé pour une profondeur 10 avec carte de gain, 116 refusés parce qu'ils ne sont pas une image unique. Les copies temporaires H1, H2 et H3 ont été supprimées. H1 avait une carte de gain. H2 restait au-delà de 8 bits après décodage. H3 avait deux images et le rôle de la seconde n'était pas nommé. `devicePhotoVerified` reste faux.

## Classes, au 2026-12-04

Aucune n'est prise en charge.

- **HEIC simple**. Une image, 8 bits annoncés, pas d'auxiliaire connu. L'essai 019 relit la note et réécrit quand même le fichier. Les données compressées n'ont pas été comparées. La classe n'est pas acceptée.
- **HDR ou carte de gain**. L'encodeur des essais 016 n'a pas produit de carte relisible. Sur les copies d'appareil, une carte a été vue, sans preuve que ses octets survivent à une écriture. La classe n'est pas acceptée.
- **Au-delà de 8 bits**. Une annonce à 10 bits, ou un décodage qui reste à 16 bits, décrit une lecture. Cela ne décrit pas une écriture. La classe n'est pas acceptée.
- **Plusieurs images ou HEIF**. L'encodeur de la 014 n'a pas produit de `public.heif` (essai ignoré). H3 avait deux images dont le rôle du second index est inconnu. La classe n'est pas acceptée.

## Écriture, lecture, dépendances

Le lecteur de l'application est celui déjà livré, ImageIO, pour la relecture de la note. ImageIO fait partie du système. Aucune licence supplémentaire. Le même cadre fournit `CGImageDestinationCopyImageSource`, et c'est précisément le chemin qui a réécrit le conteneur. Le connaître ne le rend pas sûr. `kCGImageSourceDecodeToSDR` est une conversion d'analyse. Il est exclu de toute écriture.

Le lecteur indépendant déjà disponible est ExifTool **13.36**, fichier `/opt/homebrew/bin/exiftool`, déjà installé. Il n'est pas téléchargé ni mis à jour pour cette préparation. Il n'est pas lancé ici. L'en-tête local dit : logiciel libre, redistribution et modification aux mêmes conditions que Perl. Perl se distribue au choix sous GPL ou sous Artistic License. ExifTool n'est pas dans l'application livrée (021). Le faire entrer dans le bundle sandboxé exigerait d'emporter cet outil et son runtime, sous l'une de ces licences. Cette préparation ne le retient pas comme écriture. Un essai ultérieur peut l'utiliser comme second lecteur, et seulement sur des fichiers fabriqués ou des copies autorisées, sans le mettre à jour.

Aucune autre bibliothèque n'est envisagée. En ajouter une exigerait un téléchargement, une installation, et une décision de licence qui ne sont pas faits. `libheif` et les outils qui réencodent ne sont pas un plan de repli.

Les droits actuels `com.apple.security.files.user-selected.read-write` viennent de la 021. Ils ne sont pas élargis. Ils n'autorisent pas l'écriture HEIC : la constitution 2.3.0 la refuse encore.

## Conséquence pour le jalon

Le futur essai part de fichiers fabriqués, classe par classe. Il inventorie les données compressées avant d'écrire. Il compare ces octets après. Si une classe ne peut pas être produite, préservée ou vérifiée, elle est refusée. Les copies temporaires n'arrivent qu'ensuite, pour une classe déjà acceptée, et seulement si la personne les désigne. L'application, la constitution et les droits restent en l'état jusqu'à une slice ultérieure.
