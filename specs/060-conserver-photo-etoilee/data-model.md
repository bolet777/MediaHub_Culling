# Data model: Conserver une photo étoilée

Aucune table nouvelle. Aucune migration.

## Décision après une attribution de 1 à 5

| Décision avant | Décision après |
|---|---|
| absence (`cull_decision` sans ligne) | `keep` |
| `maybe` | `keep` |
| `keep` | inchangée |
| `reject` | inchangée |

Le retrait d'étoiles, la lecture de fichier et l'ouverture n'utilisent pas cette table de transition.

## Note effective connue

Entrées déjà stockées : `cull_rating`, `cull_rating_clear`, `src_file_rating`.

| Situation | Note de 1 à 5 connue |
|---|---|
| `cull_rating.stars` entre 1 et 5 | oui, même si le fichier contredit |
| effacement local, sans ligne `cull_rating` | non |
| pas de note locale, jeton externe `stars:N` sans revue ni échec | oui |
| pas de note locale, jeton rejeté, invalide, contradictoire, illisible ou non pris en charge | non |
| aucune lecture et aucune note locale | non |

## Rattrapage

Admissible seulement si la bibliothèque a `hidden = 0`, la photo n'a pas de ligne `cull_decision`, et la note effective est connue de 1 à 5.

L'écriture ajoute `keep` avec `lib_id` et `rel_path` recopiés comme les autres décisions. Elle ne modifie pas `cull_rating`, `cull_rating_clear`, `src_file_rating`, `cull_pick_sync`, ni un fichier.

## Annulation de groupe

Pour chaque photo dont ce geste a changé la note : la note et l'effacement d'avant, comme aujourd'hui.

Pour chaque photo dont ce geste a changé la décision : la décision d'avant (`nil` ou `maybe`). Au retour, elle n'est réécrite que si la décision courante est encore `keep`.

`StarAssignment.previousDecision` et `GroupStarAssignment.decisions` ne contiennent que les photos dont la décision a changé.
