# 030 — Notes Exif et paquets XMP d'un HEIC

**Statut** : close le 2026-12-06, avec réserves. Tous les critères ne sont pas validés. Aller-retour dans la fenêtre de digiKam 8.8.0 non vérifié ; écriture MediaHub et contrôles indépendants réalisés sur copies.

Amendement 2.8.0, resserré par 2.9.0. Les règles JPEG 2.3.0 et PNG/TIFF 2.6.0 ne changent pas : une note Exif y refuse encore le fichier. L'écriture JPEG n'est pas élargie.

## Cible

L'image principale est l'item `pitm`. Une métadonnée la décrit lorsque son `cdsc` vise cet item, et au plus les vues du même groupe `altr`. L'ordre des items et l'outil producteur (`XMPToolkit`) ne choisissent pas un paquet.

La note lue et écrite est uniquement celle de ces métadonnées. Une note d'image auxiliaire, y compris la seconde grille, ne participe pas à la concordance et n'est pas modifiée : son paquet XMP, son Exif, ses données image et ses références restent en place.

Un `cdsc` qui vise à la fois l'image principale et une image hors de son groupe, ou une note sans `cdsc`, refuse l'écriture. La raison est explicite. Rien n'est écrit.

## Conversions

Relevées dans la spécification XMP, dans ExifTool 13.36 (`Rating` XMP : 0 à 5 ou −1 ; Exif `Rating` et `RatingPercent` : `int16u` ; `MicrosoftPhoto:Rating` : pourcentages 1, 25, 50, 75, 99) et dans le réglage de digiKam 8.8.0, qui recopie ces champs. Aucun champ n'hérite du −1 d'un autre.

| Champ | Type | Sans note | 1 à 5 | Rejet |
|---|---|---|---|---|
| `xmp:Rating` | entier en texte | 0, ou champ absent | 1 à 5 | −1 |
| `acdsee:rating` | entier en texte, doit égaler `xmp:Rating` | la même valeur | la même valeur | seulement la même valeur −1, pas un code propre |
| `MicrosoftPhoto:Rating` | pourcentage | 0, ou champ absent | 1, 25, 50, 75, 99 | aucune valeur. Un champ présent est une divergence |
| Exif `Rating` | SHORT ou LONG non signé | 0 | 1 à 5 | aucune. 65535 est invalide, pas −1 |
| Exif `RatingPercent` | SHORT ou LONG non signé | 0 | 1, 25, 50, 75, 99 | aucune. Pas de −1 écrit par débordement |

L'absence d'un champ ne contredit pas les autres. Un 0 explicite et une étoile se contredisent. Un état sans représentation dans un champ déjà présent n'est pas inventé : la lecture est une divergence, et l'écriture ne stocke pas −1 dans un entier non signé. « Sans note » demandé par l'application retire les champs XMP de note et écrit 0 dans les balises Exif déjà présentes. Ce n'est pas un rejet.

`digiKam:PickLabel` reste la décision, distincte de la note. Une écriture de note ne le lit ni ne le modifie.

## Écriture

Une modification explicite met à jour chaque champ de note déjà présent et chaque balise Exif déjà présente de l'image principale, dans chaque IFD de ces items. La valeur Exif doit être un SHORT ou un LONG non signé, de compte 1, tenu dans l'entrée. Sinon le fichier est refusé et n'est pas modifié.

Rien n'est créé, sauf `xmp:Rating` dans chaque item XMP qui décrit l'image principale lorsqu'il manque. Microsoft, ACDSee et les balises Exif absentes ne sont pas ajoutés. Un item qui décrit une autre image reste octet pour octet, qu'il porte une note ou non.

Les paquets ne sont ni fusionnés ni supprimés. Les références `cdsc` ne changent pas.

Les pixels, les données compressées, les images auxiliaires, l'orientation, le profil, les propriétés XMP hors note et les décisions de tri restent en dehors de cette écriture. L'autocontrôle et la restauration existants restent : le succès n'est annoncé qu'après relecture.

## Hors périmètre

Une valeur Exif hors de l'entrée, un SubIFD, ou un XMP de note que le lecteur ne comprend pas. JPEG, PNG et TIFF, sauf la lecture Microsoft déjà partagée, qui ne traite plus −1 comme un pourcentage de rejet. Aucun sidecar.
