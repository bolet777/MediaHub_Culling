# Contrat : ordre du résultat

Le résultat affiché est `displayedPhotos` après le périmètre, la recherche et les filtres. Le sens s'y applique en entier.

## Sens

| Choix | Effet |
|---|---|
| Croissant | La séquence actuelle : `rel_path COLLATE NOCASE`, puis `rel_path`. |
| Décroissant | L'inverse exact de cette séquence. |

La comparaison est celle de [research.md](../research.md), section 1. Le nombre de photos ne change pas. Le nom affiché n'est pas la clé.

## Qui lit cet ordre

- La grille et la liste.
- Les flèches, la plage (⇧-clic) et ⌘A.
- Les actions groupées, dans l'ordre du résultat (`SelectionRules.target`).
- La photo suivante et la précédente dans la vue agrandie et la comparaison.
- Le glisser-déposer de la sélection (slice 027), qui emporte la sélection encore affichée.

## Ce qui ne change pas l'ensemble

Le sens ne retire ni n'ajoute une photo. Une recherche, un filtre, une bibliothèque, une collection manuelle, une collection intelligente, une personne ou une période continuent de décider de l'ensemble. Le sens n'agit qu'après eux.

## Sélection

Un changement de sens conserve les identifiants sélectionnés et la photo principale. Il ne passe pas par la réduction « changement de vue ». La photo principale est révélée si elle n'est pas déjà entièrement visible. Sans photo principale, aucune autre photo n'est choisie ni révélée.

## Préférence

Clé `librarySortDirection`. Portée : l'application. Défaut : `ascending`. Détail : [data-model.md](../data-model.md), `LibraryPresentationPreference.sortDirection`.
