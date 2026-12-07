# Contrat : voile de rejet

## Où

La couche image de la vignette, grille ou liste, quand les trois conditions sont vraies :

1. la décision affichée est rejeter ;
2. la photo est présente (ni indisponible, ni illisible) ;
3. une image de vignette est affichée.

Opacité de départ : `0.80` (atténuation d’environ 20 % vers le fond de tuile). Une seule valeur dans l’application.

## Où ce n’est pas

Opacité `1` pour conserver, à revoir, sans décision, image absente, photo indisponible, photo illisible.

Ne sont pas assombris : le nom, les étoiles, l’icône de décision, le cadre de sélection, la coche des autres photos d’un groupe, les badges d’erreur, l’aperçu détaillé, la vue agrandie, la comparaison, le fichier, l’image décodée, le cache.

En liste, seule la vignette d’environ 32 pt est concernée.

## Après coup

`prepareForReuse` et tout changement de décision remettent l’opacité avant de montrer la photo suivante. Passer de rejeter à une autre décision retire le voile sans remplacer l’image par celle d’une autre photo.

Un essai manuel peut déplacer `0.80` vers une valeur de `0.75` à `0.85`. La valeur finale est notée dans le compte rendu. Une valeur hors de cet intervalle ne se fait pas en silence.
