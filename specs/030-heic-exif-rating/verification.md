# Vérification — 030

**Date** : 2026-12-06. **Statut** : **close le 2026-12-06, avec réserves**. Tous les critères ne sont pas validés. L'essai dans la fenêtre reste non coché dans `tasks.md`. Commit local, aucun push, aucune installation dans `/Applications`. Les scripts de lancement ne sont pas modifiés.

Aller-retour dans la fenêtre de digiKam 8.8.0 non vérifié ; écriture MediaHub et contrôles indépendants réalisés sur copies.

## Tests automatisés

Filtres exécutés le 2026-12-06, 0 échec. `swift build` réussit.

- `HEICGainMapFamilyTests` (16 tests, 3 ignorés sans variable d'environnement) : note auxiliaire différente exclue de la concordance et inchangée après 4 étoiles, « sans note » et refus ; entier non signé 65535 invalide, jamais réécrit en −1 ; notes concordantes, plusieurs IFD, deux items XMP
- `HEICFileWriteProtectionTests` (20)
- `FileRatingRulesTests` (7) et `RatingMetadataReadTests` (6)

`CULLING_HEIC_EXIF=1` : la copie isolée passe par `RatingFileWrite`, constat images auxiliaires et métadonnées hors note identiques, note relue 4, aucun sidecar. Le dernier item XMP, celui de la seconde image, est octet pour octet.
- `HEICFileWriteProtectionTests` (valeur Exif non modifiable sur place refusée ; deux items XMP non fusionnés ; tour d'écriture décodable)
- `CompatibleNoteWriteTests` et `FileWriteProtectionTests` (JPEG, PNG, TIFF)
- `RatingSyncCatalogTests`, `PreviewControllerTests`, `ViewerControllerTests`, `DecisionChoiceStyleTests`

`CULLING_HEIC_EXIF=1` : la copie `/tmp/culling-heic-exif/source.HEIC`, même empreinte que l'original, passe par `RatingFileWrite`. Résultat vérifié : pixels, contenu compressé, images auxiliaires, métadonnées hors note, note relue `4`. Aucun sidecar. L'original et la copie source restent `9de1c00c35aa248a82c966033b7c631fcc5eb080b61ff42fbd19fd21263f8130`.

ExifTool sur le fichier produit `/tmp/culling-dk/after-mediahub-4.HEIC` : IFD0 `Rating` 4, IFD0 `RatingPercent` 75, `xmp:Rating` 4, `acdsee:rating` 4, `MicrosoftPhoto:Rating` 75. Orientation inchangée. `Notes` Varlens et les deux `XMPToolkit` (Image::ExifTool 13.36 et XMP Core 6.0.0) toujours présents.

## digiKam

Processus lancé avec `--database-directory ~/culling-dk-isolated/db` et `--config ~/culling-dk-isolated/digikamrc`. L'assistant a été parcouru dans la fenêtre : collection limitée à `~/culling-dk-isolated/album`, base dans `~/culling-dk-isolated/db`, « Add information to files ». `~/Library/Preferences/digikamrc` et `/Volumes/Photos/Photos/_Management/DigiKam` n'ont pas changé d'instant ni de taille (1796538660).

digiKam a enregistré le HEIC. Sa colonne `ImageInformation.rating` est restée `-1` : la note 2 du fichier n'a pas été lue dans la base. La vignette n'est pas exposée à l'accessibilité, donc « Reread Metadata From Selected Files » est resté désactivé. La prise de contrôle graphique de Cursor est refusée (Accessibilité et enregistrement de l'écran). Le processus a été quitté.

L'aller-retour dans la fenêtre de digiKam n'est pas vérifié. La copie de travail à 4 étoiles est `~/culling-dk-isolated/album/IMG_20250410_0019.HEIC` (SHA-256 `c11b96b7fac7597552f12ffcd3e7aff3d5578601fd7a9132189ae3b0c305d20f`), recopiée aussi dans `mediahub-4-reference.HEIC`. La copie de référence à 2 étoiles, même empreinte que l'original, est `rating-2-before.HEIC`.

Moteurs dans le code de digiKam 8.8.0, pas déduits des seules cases. Lecture : si « Read Metadata From Files With ExifTool » est faux, Exiv2 0.28.5 lit le fichier en premier et ExifTool n'est appelé que si cette lecture échoue ou revient vide. Si la case est vraie, `MetaEngine::load` ne lit pas le fichier et `loadUsingExifTool` le lit (`-TagsFromFile -all:all -o -.exv`), puis Exiv2 interprète ce conteneur en mémoire. `loadUsingLibheif` est compilé mais sa condition d'extension est toujours vraie : il ne charge pas un `.HEIC`. Écriture : si « Write Metadata To Files With ExifTool » est faux, `BmffImage::writeMetadata` d'Exiv2 0.28.5 refuse le HEIC (« Writing to BMFF images is not supported ») et il n'y a pas de repli. Si la case est vraie, Exiv2 n'écrit qu'un `.exv` temporaire et ExifTool applique cet `.exv` au fichier (`-overwrite_original`).

La configuration isolée a maintenant les deux cases à vrai et `ExifTool Path` vers `…/digikam.app/Contents/bin`. Le binaire `exiftool` de ce dossier répond 13.36. Mode d'écriture 0, sidecar de lecture désactivé, synchronisation différée désactivée, enregistrement de la note activé. La configuration personnelle n'a pas été écrite.

## Limite de clôture

Aller-retour dans la fenêtre de digiKam 8.8.0 non vérifié ; écriture MediaHub et contrôles indépendants réalisés sur copies. La base isolée montrait encore `ImageInformation.rating` à −1 au moment où la fenêtre a été quittée. Cette observation n'est pas une relecture ni une écriture depuis la fenêtre. Aucun critère non exécuté n'est marqué fait.
