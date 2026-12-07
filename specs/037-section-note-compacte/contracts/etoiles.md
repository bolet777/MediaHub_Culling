# Contrat : étoiles (parité vignettes ↔ inspecteur)

## Règle unique (`ThumbnailStarClick`)

Pour un clic sur l’étoile de rang `rank` (1…5) avec note courante affichée `current` (nil = sans note 1–5) :

| rank | current | Résultat |
|------|---------|----------|
| 1 | 1 | `nil` → sans note (effacement) |
| 1 | >1 ou nil | `PhotoRating(1)` |
| 2…5 | * | `PhotoRating(rank)` |

## Où s’applique la règle

- Bande de vignette : `PhotoGrid.applyStarClick` → `ThumbnailStarClick.value` → `onRate`.
- Inspecteur une photo : **DOIT** appeler la même fonction avant `rate(_:)`.
- Inspecteur groupe : même règle sur la note uniforme ou mixte ; si mixte, clic définit une note commune (comportement actuel `rateGroup`).

## Écart actuel (à corriger en implémentation)

`DecisionRatingRow.starButton` appelle toujours `rate(PhotoRating(rank))` sans bascule sur rank 1. La slice 037 ferme cet écart.

## Accessibilité

- Libellé étoile `rank` : `DecisionRatingCopy.starLabel(rank)`.
- Si `current == 1` et `rank == 1` : ajouter « Retire la note » au libellé ou à la valeur annoncée.
- Pas de fraction « n sur 5 » dans l’inspecteur (la valeur annoncée peut rester « 3 étoiles » pour VoiceOver si utile).

## Raccourcis (inchangés)

- Touches 1–5 : note directe.
- Touche 0 : sans note (`rate(nil)` avec logique `clearRating` / `setRating(nil)` existante).