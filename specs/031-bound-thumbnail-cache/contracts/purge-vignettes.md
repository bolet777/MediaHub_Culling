# Contrat : purge des vignettes

Ce que `ThumbnailLoader` garantit à la grille et aux tests. Les nombres sont ceux de [data-model.md](../data-model.md).

## Lectures

1. Une clé déjà en mémoire est rendue sans décodage et sans liste du dossier.
2. Une clé absente de la mémoire et présente comme JPEG décodable est lue depuis le disque, puis comptée dans le budget mémoire.
3. Une clé absente, illisible, ou dont le fichier dépasse `DiskBudget.singleFileLimitBytes`, est régénérée depuis l’original si l’appel l’autorise. L’original n’est pas ouvert en écriture.
4. Le fichier régénéré n’est conservé que s’il respecte `singleFileLimitBytes`. Le tampon n’est retenu que s’il respecte `MemoryBudget`.
5. Deux `load` de la même clé peuvent finir dans n’importe quel ordre. Le fichier final est un JPEG de cette clé. L’affichage continue de rejeter un résultat dont la cellule a changé de demande : ce contrat ne déplace pas cette règle.

## Écritures

1. L’écriture d’une vignette reste un remplacement atomique dans le dossier de cache.
2. Le temporaire est enregistré avant l’écriture et retiré de la liste vivante à la fin, réussie ou non.
3. Quatre décodages au plus restent simultanés pour l’ensemble des chargeurs du même dossier.
4. Tant que des écritures déjà lancées ne sont pas finies, la somme gérée peut dépasser `limitBytes` d’au plus `temporaryOvershootBytes`. Cette somme est commune à ces chargeurs.

## Purge

1. Elle ne s’exécute pas sur le fil qui a demandé la vignette pour l’affichage.
2. Elle ne liste le dossier que pour reconstruire un index absent ou illisible, une fois par reconstruction.
3. Victimes, dans l’ordre : temporaires enregistrés sans écrivain, puis entrées gérées au `lastUsed` le plus ancien. Une entrée en cours de lecture ou d’écriture n’est pas une victime.
4. Elle applique `PathGuard` à chaque victime. Au premier candidat illégal, l’issue est `refused` si le dossier lui-même est illégal, sinon le candidat est sauté comme obstacle.
5. Une suppression en échec produit `incomplete` et arrête cette passe.
6. L’indisponibilité d’une bibliothèque n’entre pas dans le choix des victimes.
7. Le catalogue, les dossiers de photos et les scripts de lancement ne sont pas des paramètres de cette purge.

## Reprise

1. Un dossier déjà rempli n’est pas vidé avant la première purge.
2. Un nom de 64 hexadécimaux et d’extension `.jpg`, fichier régulier, est adoptable.
3. Tout autre nom est un obstacle.
4. Après interruption, un JPEG final déjà en place reste une entrée. Un index tronqué est illisible et suit la règle de reconstruction.
