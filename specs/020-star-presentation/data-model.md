# Modèle — 020 bande d'étoiles

Aucune table. Aucun champ de catalogue. La note affichée reste celle de la slice 019.

## NoteBand

Traduction visuelle d'une clé déjà calculée. La cellule ne produit pas la clé.

| Champ | Contrainte |
|---|---|
| `NoteBand.kind` | `stars` ou `review`. Rien d'autre. Pas d'état d'attente. |
| `NoteBand.filledCount` | Présent seulement pour `stars`. Entier de 0 à 5 inclus. 0 signifie « Sans note », pas « À vérifier ». |
| `NoteBand.accessibilityLabel` | « Sans note », « 1 étoile », « n étoiles » ou « À vérifier ». |

La clé reçue se lit ainsi, sans rappeler la priorité :

- absente ou 0 → `stars`, `filledCount` 0 ;
- 1 à 5 → `stars`, ce nombre ;
- au-dessus de 5 → ramené à 5, la clé publiée ne dépasse pas 5 ;
- négative → `review`.

## Choix du bouton

Le choix actif est `activeNoteFilter`, déjà exclusif des autres vues. Le bouton fermé affiche « Étoiles » quand il est vide, sinon le titre existant du choix (`NoteFilterText.choiceTitle`). Les nombres du menu sont `noteFilterCounts`, les mêmes que la section « NOTES ».

## Bande

Hauteur 18 points, écart 4 points sous l'image, pour toutes les photos. La bande ne couvre pas l'image. Elle n'est pas un bouton.
