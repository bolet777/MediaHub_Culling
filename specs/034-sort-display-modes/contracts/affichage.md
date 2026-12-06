# Contrat : vignettes et liste

Les deux modes présentent le même `displayedPhotos`. Le mode ne change pas l'ensemble ni l'ordre.

## Boutons

À droite de **Filtres**, dans la rangée recherche : **Trier**, puis **Affichage**. Même taille que **Filtres**. Fond sombre chaud, bordure discrète, icône fine. Cuivre et pêche seulement pendant que le menu de ce bouton est ouvert.

| Bouton | Entrées | Icône | Valeur accessible |
|---|---|---|---|
| Trier | Croissant, Décroissant | flèches haut et bas, dans les deux sens | le sens en cours |
| Affichage | Vignettes, Liste | grille, ou liste selon le mode | le mode en cours |

L'entrée en cours a une coche et le trait sélectionné. Un seul volet d'en-tête est ouvert. Échap ou un clic à l'extérieur ferme sans changer le choix. Choisir l'entrée déjà active ne déplace ni l'écran ni la sélection.

Marqueurs : `sort-button`, `display-button`. Menus ouverts : `sort-option`, `display-option`. `density-button` n'existe pas.

## Vignettes

La grille actuelle. `GridMetrics` décide du nombre de colonnes selon la largeur. Les cellules, les étoiles, les décisions et le clavier restent ceux d'aujourd'hui.

## Liste

Une colonne. Ligne compacte : petite vignette, nom de fichier tronqué, étoiles, décision. Même demande de vignette que la grille. Pas de colonne de plus. Pas de regroupement. Pas de tri au clic sur un en-tête.

Gestes repris tels quels :

- clic, ⌘-clic, ⇧-clic, ⌘A, zone vide ;
- flèches avec une seule colonne (précédent / suivant dans le résultat) ;
- ouverture de la vue agrandie (Espace, double-clic), sous les gardes déjà en place ;
- étoiles et décisions, au clavier et sur les étoiles de la ligne ;
- glisser la sélection vers une collection manuelle ; une collection intelligente refuse.

La sélection et la photo principale survivent au changement de mode. La révélation suit le même contrat que l'ordre.

## Préférence

Clé `libraryDisplayMode`. Portée : l'application. Défaut : `thumbnails`. Détail : [data-model.md](../data-model.md), `LibraryPresentationPreference.displayMode`.

## Fenêtre et accessibilité

Dans la fenêtre minimale déjà admise (1 020 × 640), les boutons restent entiers. Ils peuvent passer à la ligne sous la recherche. Une ligne de liste garde la vignette, les étoiles et la décision visibles ; le nom encaisse le manque de place. Le clavier atteint les boutons, parcourt le menu, et Échap rend le clavier à la grille. VoiceOver annonce le nom, le choix, et le contenu d'une ligne. La couleur n'est pas la seule marque.

## Performance

Passer en liste ne découvre pas le dossier et ne décode pas le résultat entier. Les budgets de vignettes restent ceux de la slice 031. Une cellule qui disparaît annule encore son chargement.
