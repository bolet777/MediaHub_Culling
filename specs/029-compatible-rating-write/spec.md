# Feature Specification: Écrire la note dans les formats compatibles

**Feature Branch**: `029-compatible-rating-write` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created**: 2026-12-05

**Status**: Draft

**Input**: Étendre l'écriture des étoiles aux formats dont la note peut être inscrite dans le fichier, sans sidecar, sans réencodage, et dire clairement pourquoi une écriture n'a pas eu lieu. Coordonné avec `028-clarify-write-grant` : le sélecteur de dossier explique lui-même la demande, sans fenêtre empilée devant lui.

## Usage

La personne note une photo ou un groupe. La note est d'abord celle de Culling. Quand le fichier peut recevoir `xmp:Rating` sans perdre ses pixels ni ses autres métadonnées, Culling recopie cette note dans le fichier après l'autorisation du dossier déjà ajouté. Sinon la note reste dans Culling et le message dit pourquoi, pour cette photo ou pour le groupe.

## Limites retenues

- JPEG : le paquet XMP standard est édité. Un JPEG progressif est accepté s'il n'a pas d'index MPF. Un XMP étendu, un second paquet standard, un EXIF `Rating` ou `RatingPercent`, une note discordante, ou un index MPF bloque le fichier : la note ne peut pas y être vérifiée sans risque.
- HEIC et HEIF : la voie déjà livrée reste. Une structure non comprise est un refus de structure, pas un format déclaré impossible.
- PNG : le bloc XMP iTXt ou tEXt non compressé est édité ou ajouté. Les autres blocs restent. Un XMP compressé ou plusieurs blocs XMP bloquent le fichier.
- TIFF classique : la balise XMP existante est mise à jour, ou une balise XMP est ajoutée sans déplacer les données d'image. BigTIFF refusé.
- DNG, GIF, WebP et RAW propriétaires : pas d'écriture. Chacun est nommé comme non pris en charge par Culling, pas comme un format où la note serait impossible en soi.
- `digiKam:PickLabel` ne change pas : il reste distinct des étoiles, et limité au JPEG déjà prévu.
- Aucun sidecar.

## Critères

- Une note écrite est relue dans le fichier, hors du catalogue.
- Les pixels, l'orientation, le profil et les métadonnées hors note d'un PNG ou d'un TIFF temporaire restent.
- Un refus laisse le fichier octet pour octet.
- Le message nomme la photo, la cause établie, et l'action utile. Une cause non établie reste un message général, avec le détail technique.
- L'autorisation du dossier n'est demandée que si elle peut permettre l'écriture. Annuler garde la note locale et ne redemande pas tout seul.
- Un groupe affiche réussites, échecs et formats non pris en charge. Une nouvelle tentative ne reprend pas un fichier changé entre-temps.
