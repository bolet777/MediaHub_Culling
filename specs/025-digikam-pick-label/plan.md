# Plan : Décision digiKam dans l'image

## Principes

- **I.** La grille montre tout de suite les décisions du catalogue. La vérification des fichiers vient après.
- **II.** Aucune dépendance vers digiKam. Son absence ne bloque rien.
- **III.** Amendement 2.5.0 : seul `digiKam:PickLabel` sur un JPEG à un paquet XMP standard. Même signet que les notes. Pas de sidecar.
- **IV.** `cull_decision` reste la décision affichée. `cull_pick_sync` garde l'étiquette lue, la relation et le dernier état commun. Une relecture ne remplace une décision que dans les cas de la spec.
- **V.** Le travail est sur le `WorkScope` de la bibliothèque, annulé avec elle. La progression est une ligne dans l'en-tête.
- **VI.** Copies et catalogues temporaires. La mesure à 100 000 lignes ne crée pas 100 000 fichiers.

## Forme

`PickLabelXMP` ne touche que `PickLabel`. `PickLabelFile` lit l'en-tête JPEG jusqu'au scan (2 Mo au plus) et écrit par les protections déjà utilisées pour les notes, dans un chemin séparé. `PickSyncIndexer` compare taille et date de `src_asset` à celles déjà observées. `PickPlan` ne met en file que les JPEG nouveaux, de date ou de taille différente, ou tous les JPEG pris en charge si la relecture est forcée. Les autres formats sont marqués sans être ouverts.

## Écart

[docs/02-architecture.md](../../docs/02-architecture.md), section 4, ne décrit encore que l'écriture des étoiles. Il n'est pas réécrit. La règle applicable est la constitution 2.5.0.
