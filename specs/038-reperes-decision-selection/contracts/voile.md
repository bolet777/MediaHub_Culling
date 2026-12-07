# Contrat : voile de rejet

## Où

La couche image de la vignette, grille ou liste, quand les trois conditions sont vraies :

1. la décision affichée est rejeter ;
2. la photo est présente (ni indisponible, ni illisible) ;
3. une image de vignette est affichée.

Opacité : `0.50`. La couche image est à moitié vers le fond de tuile. Une seule valeur dans l’application.

La valeur de départ était `0.80`, dans une plage d’ajustement `0.75` à `0.85` (atténuation d’environ 20 %). `0.50` dépasse cette plage. Elle est adoptée ici, et non appliquée en silence. Cette plage est close : une autre opacité exige une nouvelle révision de ce contrat.

## Où ce n’est pas

Opacité `1` pour conserver, à revoir, sans décision, image absente, photo indisponible, photo illisible.

Ne sont pas assombris : le nom, les étoiles, l’icône de décision, le cadre de sélection, la coche des autres photos d’un groupe, les badges d’erreur, l’aperçu détaillé, la vue agrandie, la comparaison, le fichier, l’image décodée, le cache.

En liste, seule la vignette d’environ 32 pt est concernée.

Le grand X bronze incrusté de [reperes.md](reperes.md) est une autre couche, au-dessus de l’image. L’opacité `0.50` ne l’assombrit pas. Le cadre cuivre reste au-dessus de ce X.

## Après coup

`prepareForReuse` et tout changement de décision remettent l’opacité avant de montrer la photo suivante. Passer de rejeter à une autre décision retire le voile sans remplacer l’image par celle d’une autre photo. Une cellule réutilisée pour un nouveau rejet retrouve `0.50` seulement lorsque l’image de cette photo est affichée.
