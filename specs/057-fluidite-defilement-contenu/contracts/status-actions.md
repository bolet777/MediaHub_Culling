# Contrat — actions de la ligne d'état

La grille, le classement, la pagination, les filtres, l'atténuation et l'ancre de largeur ne changent pas. Seule la façon de choisir la présentation des actions change.

## Large

Quand les boutons tiennent dans la largeur proposée :

- chaque action reste un bouton, dans l'ordre déjà défini ;
- « Détails » ouvre le popover de détail existant ;
- le marqueur `content-search-details-menu` est absent ;
- aucun bouton surgissant AppKit n'est créé pour cette rangée.

## Étroit

Quand les boutons ne tiennent pas :

- un seul bouton, libellé `ContentSearchText.StatusLine.detailsMenu`, marqueur `content-search-details-menu` ;
- son popover liste « Détails » puis les autres actions, avec les mêmes libellés d'accessibilité ;
- le marqueur `content-search-details` de la branche large est absent.

## Défilement

Disposer la grille ne reconstruit pas les deux présentations. Le choix est réévalué si la largeur disponible ou la liste des actions change.
