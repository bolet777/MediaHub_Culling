# Contrat — essai avant intégration

Pas d'interface. Pas d'original. Les tâches W03, W05, W06 et W08 de la slice 019 s'exécutent ici, sur des copies, et restent décochées tant que l'essai n'a pas eu lieu.

## Ordre

1. Images fabriquées sous `/tmp`, comme l'essai déjà consigné. Lecture de la note initiale, écriture, remplacement, effacement.
2. Relecture par le lecteur de l'application et par `exiftool`, sans installer ni mettre à jour cet outil.
3. Constats de [data-model.md](../data-model.md) : `ConstatPreservation.note`, `.pixels`, `.contenuCompresse`, `.imagesAuxiliaires`, `.metadonneesEtrangeres`.
4. Erreur, interruption, fichier modifié entre-temps, restauration depuis `SauvegardeEcriture.emplacement`.
5. Copies temporaires, seulement après l'accord sur les six fichiers proposés dans [research.md](../research.md). Les originaux ne sont pas le sujet de l'écriture.

## Issue

Pour chaque format, `PreuveFormat.acceptee` et la liste des constats `nonVerifie`. Un format refusé le reste. Aucun `nom.ext.xmp` n'est créé.

## Hors essai

DNG, GIF, WebP, catalogue digiKam, sidecars personnels, application lancée sur une bibliothèque.
