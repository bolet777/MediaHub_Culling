# Contrat de présentation — slice 056

Contrat visuel. Aucune API publique nouvelle.

## Rangée

- Un seul contrôle dont le marqueur est `filters-clear-all` lorsque la recherche par contenu est active.
- Le marqueur `content-search-clear` est absent de la rangée nominale et présent dans le bandeau `searchFailed`.
- « Détails » (pêche) et « Tout effacer » (gris) sont sur le bord droit, séparés par un filet vertical de 1 pt.
- La coche précède uniquement le libellé d'analyse terminée. Elle est `accessibilityHidden`.
- `content-search-status-line`, `content-search-details`, `content-search-chip`, `filter-chips` gardent leur nom.

## Carte faible

- Fond `Theme.card`, bord `Theme.separator`, coins arrondis.
- Loupe `magnifyingglass` en `Theme.peach`, `accessibilityHidden`, puis un filet vertical.
- Titre : graisse semibold, couleur de texte principale ou pêche selon le titre existant — le titre reste la chaîne `bannerTitle` (aujourd'hui pêche dans le code ; la maquette le met en gras sur fond carte). **Choix** : titre en gras, couleur `Theme.textPrimary`, sous-titre `Theme.textSecondary`, pour coller à la maquette sans changer les mots. Le bouton reste pêche, bordé.
- À une largeur où la variante côte à côte ne tient pas, le bouton est entièrement sous le bloc de texte, dans la carte.
- Pas de `.fixedSize(horizontal: false, vertical: true)`.

## Bande de vue

- Fond `Theme.card`, bord `Theme.separator`.
- Icône à gauche (`accessibilityHidden`), texte flexible tronqué au milieu, bouton de sortie en pastille `QuietButtonStyle` avec `arrow.right` à la place de `xmark`.
- Le libellé du bouton et son `accessibilityLabel` sont ceux du catalogue.
- `note-filter-bar` et `note-filter-clear` restent.

## Espacement

- `VStack` de l'en-tête : `spacing` 8.
- Aucune vue vide entre `FilterSearchRow` et `FilterChips`.
- Hauteur d'union `library-header` + `keyword-filter-bar` sur la scène capture, strictement plus petite qu'avant. Les deux nombres sont dans `verification.md`.
- Taille minimale de fenêtre : toujours au plus 1 020 × 640, et égale à la référence des tests de période lorsqu'ils comparent avant/après sélection.
