# Modèle — actions de la ligne d'état (slice 057)

Aucune donnée persistée, aucun réglage nouveau. Le choix de présentation vit le temps d'une disposition.

## Rangée d'actions

| Champ | Sens |
|-------|------|
| Actions | Celles déjà fournies par la ligne d'état, sans « Tout effacer » quand la pastille l'affiche déjà |
| Largeur disponible | Largeur proposée à ce groupe |
| Largeur idéale | Largeur des boutons en ligne, mesurée à l'apparition et quand la liste des actions change |
| Branche | En ligne si la largeur disponible couvre la largeur idéale ; sinon le bouton « Détails ▾ » |

Une seule branche interactive est montée. La largeur idéale n'est plus remesurée à chaque défilement. Une nouvelle largeur disponible ou un changement d'actions peut faire basculer la présentation.

## Bouton étroit

Même libellé que l'ancien menu (`ContentSearchText.StatusLine.detailsMenu`, « Détails ▾ »), même marqueur `content-search-details-menu`, même nom d'accessibilité que « Détails ». Le popover reprend les mêmes actions : ouvrir le détail, puis les actions qui ne tenaient pas en ligne. Ce n'est pas un `Menu` AppKit.

## Branche large

Inchangée : un bouton par action, « Détails » ouvre le même popover de détail qu'avant. Marqueur `content-search-details`.
