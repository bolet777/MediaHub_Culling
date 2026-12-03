# Contrat — écriture de note, non exécutée

Cette slice ne l'implémente pas. Le contrat fixe ce qu'une slice suivante aurait à tenir. Aucun essai sur une photo personnelle, même recopiée, tant que le plan d'écriture n'est pas accepté. Les essais ultérieurs utilisent des copies dans un dossier temporaire.

## Deux faits

- « Note enregistrée » : l'intention Culling est dans le catalogue. La rangée peut le dire dès que l'écriture catalogue a réussi.
- « Note écrite dans le fichier » : une relecture de la copie vérifiée, après remplacement, retrouve la même étoile. Cette phrase est interdite dans tous les autres cas, y compris un échec partiel, un refus de sandbox, un fichier changé entre-temps, ou une note seulement écrite dans le catalogue.

## Avant de remplacer

1. La personne a demandé l'écriture pour ces photos.
2. Le format a une voie prouvée, ou la voie est un sidecar et la personne a accepté cette limite.
3. La taille, la date et la note externe sont encore celles affichées. Sinon refus, sans écriture.
4. Une copie intégrale des octets existe hors du dossier de photos, supprimée seulement après une relecture conforme, conservée en cas d'échec le temps du diagnostic de l'essai.
5. L'écriture se fait sur une seconde copie. La relecture y vérifie l'étoile, l'égalité des pixels décodés, le nombre d'images du conteneur, la présence des mots-clés, des noms et des autres champs XMP qui étaient là, et, pour un HEIC, les images auxiliaires.
6. Un contrôle échoue : la seconde copie est écartée, l'original reste, le message dit que le fichier n'a pas été modifié.

## Voies, d'après l'essai du 2026-12-03

| Format | Intégré | Sidecar |
|---|---|---|
| JPEG | candidat non prouvé sur une photo réelle | recours si l'intégré échoue le contrôle |
| PNG | non retenu : la voie qui garde le fichier n'écrit pas la note | candidat |
| HEIC | non retenu : le conteneur est réécrit et le HDR n'a pas été mesuré | candidat |
| DNG | hors premier périmètre | hors premier périmètre |

Le sidecar créé se nomme `nom.ext.xmp`. Un sidecar déjà présent n'est pas réécrit en entier. S'il n'est pas amendable en ne changeant que les champs de note, l'écriture est refusée.

Les champs Microsoft et ACDSee ne sont mis à jour que s'ils existent déjà, pour la même valeur. Aucun autre champ n'est ajouté.

## Hors contrat

Catalogue digiKam, pixels, mots-clés, personnes, HDR, décisions, indicateurs, renommage, sandbox de cette préparation, constitution tant que l'amendement proposé n'est pas accepté.
