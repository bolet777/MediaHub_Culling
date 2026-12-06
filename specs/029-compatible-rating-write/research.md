# Matrice d'écriture des notes — 2026-12-05

Lecture actuelle : `xmp:Rating` via ImageIO pour JPEG, TIFF, PNG, HEIC. GIF et WebP embarqués ne sont pas lus (décision antérieure, sidecars seulement). L'écriture livrée avant cette slice : JPEG à un paquet XMP standard, et HEIC dont la structure est déjà comprise. Rien n'est réencodé. Aucune bibliothèque tierce : ImageIO, et des éditeurs d'octets déjà présents.

| Format | Lecture de la note | Écriture intégrée sûre | Décision |
|---|---|---|---|
| JPEG baseline, un paquet XMP standard | Oui | Oui, déjà livrée | Conservée |
| JPEG sans XMP | Oui (absence) | Oui : un paquet APP1 est inséré, le scan n'est pas touché | Déjà possible, conservée |
| JPEG progressif | Oui | Oui si un seul paquet standard : les scans sont recopiés et comparés | Ajoutée |
| JPEG avec XMP étendu (un standard + segments d'extension) | Partielle | La note n'est pas relue de façon fiable tant que le segment d'extension est conservé | Refus de structure |
| JPEG à plusieurs paquets XMP standard, EXIF Rating, note discordante, index MPF | Oui ou « à vérifier » | Non sans risquer un décalage ou une contradiction | Refus de structure |
| HEIC / HEIF compris par la voie 023 | Oui | Oui, déjà livrée | Conservée. HEIF suit la même voie |
| HEIC d'une autre structure | Selon le fichier | Non sans réécrire le conteneur au hasard | Refus de structure, fichier intact |
| PNG | Oui | Oui : bloc iTXt ou tEXt XMP, CRC recalculé, IDAT inchangé | Ajoutée |
| PNG, XMP compressé ou plusieurs blocs XMP | Oui | Non | Refus de structure |
| TIFF classique | Oui | Oui : balise 700 mise à jour ou ajoutée, bandes d'image au même endroit | Ajoutée |
| BigTIFF | Non garanti | Non | Refus de structure |
| DNG | TIFF en principe | Non vérifié sur un DNG représentatif. Le traiter comme un TIFF quelconque serait une généralisation | Refus, format non pris en charge par Culling |
| WebP | Non lue dans Culling | Conteneur RIFF éditable en principe. La relecture ImageIO et un outil indépendant ne sont pas établis ici | Pas d'écriture |
| GIF | Non lue dans le fichier | Bloc d'application fragile | Pas d'écriture |
| RAW propriétaires (CR2, CR3, NEF, ARW, RAF, ORF, RW2 et autres) | Non | Chaque fabricant range l'XMP autrement. Aucun n'est vérifié | Pas d'écriture, aucun traitement commun |

Les décisions `digiKam:PickLabel` restent sur le JPEG à un paquet XMP standard. Elles ne suivent pas cette extension.
