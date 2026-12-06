# Plan : notes dans les formats compatibles

1. Amendement 2.6.0 : PNG et TIFF classique, mêmes limites de note que le JPEG. DNG, WebP, GIF et RAW restent fermés.
2. Éditer les octets du PNG et du TIFF. Vérifier les pixels, les données compressées et les métadonnées hors note. Remettre l'original si la vérification échoue.
3. JPEG : accepter le progressif et l'XMP étendu recopié. Garder les refus MPF, EXIF Rating et paquets standard multiples, classés comme structure.
4. HEIF : même voie que le HEIC. Une structure incomprise n'est plus présentée comme un format impossible.
5. Messages : autorisation, verrou, volume en lecture seule, fichier absent, format non pris en charge, structure, erreur générale avec détail. Le sélecteur de dossier porte l'explication (slice 028). Pas de fenêtre devant lui.
6. Après une autorisation valide, reprendre les écritures en attente. Une annulation ne relance pas la demande. Un groupe donne un bilan. Une nouvelle tentative ignore un changement externe.
7. Tests temporaires. `exiftool` quand il est présent. Pas de commit.
