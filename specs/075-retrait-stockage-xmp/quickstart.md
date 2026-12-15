# Quickstart : contrôle manuel de 075

Sur des **copies** seulement. La slice ne lit et n'écrit aucune photo : elle change le catalogue privé de l'application.

## Préparation

1. Reprendre le dossier jetable de 074 (par exemple `~/Desktop/culling-074/`), ou en refaire un : une dizaine de photos avec leurs `.xmp` voisins, et un JPEG sans `.xmp`.
2. Lancer l'application isolée : `./Scripts/run-app.sh --isolated`.

## Les 4 étapes

1. **Mots-clés** : ajouter le dossier comme bibliothèque (ou rouvrir celle de 074). Le panneau des mots-clés n'indique que la provenance « image ». Aucun avertissement ne parle d'un fichier annexe.
2. **Personnes** : la section « Personnes » ne montre que des noms écrits dans les images. L'aide de la section dit « GIF et WebP : les noms ne sont pas lus ».
3. **Notes** : poser une note sur une copie avec écriture activée. Le filtre des notes ne propose aucune provenance « sidecar ».
4. **`.xmp` intacts** : les `.xmp` de la copie ont la même taille et la même date qu'avant.

## Catalogue de l'application principale

La migration v22 s'exécute à la prochaine ouverture de l'application principale. Elle ne touche aucune photo. Les 11 photos encore liées à un `.xmp` (mesure du 15/12, en lecture seule) perdent leur lecture et sont relues une fois, depuis l'image seule. Décisions, notes, collections et mots-clés posés dans Culling restent.

Après l'ouverture, je peux relire le catalogue en lecture seule pour confirmer : plus de table `src_sidecar`, plus de colonnes `.xmp`.

## Hors contrôle (couvert par les tests)

La migration d'un catalogue d'avant 075 : `NoSidecarStorageMigrationTests`.
