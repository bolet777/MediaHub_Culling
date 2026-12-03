# Contrat — note affichée et filtre

La livraison de lecture. Aucune écriture de fichier.

## Rangée existante

Les identifiants `decision-rating-star-1` à `decision-rating-star-5` et `decision-rating-clear` restent. Le geste écrit l'intention Culling, pas le fichier.

Sous les étoiles, une ligne de provenance, courte :

- « Fichier » ou « Sidecar » quand la note affichée vient de l'externe et qu'aucune intention ne la couvre.
- « Culling » quand l'intention est une note ou un effacement.
- « Différente du fichier » ajouté lorsque l'intention et l'externe lisible ne concordent pas, y compris après un effacement dont la valeur observée n'est plus celle du fichier.
- « Lecture impossible » lorsque la dernière note externe connue est gardée parce que la relecture a échoué.
- « Notes contradictoires » lorsque Microsoft ou ACDSee ne suit pas `xmp:Rating`. Pas d'étoile choisie dans ce cas, sauf une intention Culling, qui reste affichée avec le libellé.
- « Rejet dans le fichier », « Note invalide », « Lecture impossible », « Note intégrée non lue » pour les autres états à vérifier.

Ces états restent dans la bibliothèque entière. Ils ne sont pas classés « Sans note ». Leur décompte est la rangée « À vérifier ».

Le bouton `decision-rating-release`, libellé « Reprendre la note du fichier », retire l'intention locale de la sélection. Il n'apparaît que si une étoile ou un effacement Culling existe. Il n'a pas de raccourci. Son aide dit qu'aucun fichier n'est modifié. L'identifiant de la provenance est `decision-rating-provenance`.

## Section

Titre « NOTES ». Sept rangées :

| Identifiant | Libellé |
|---|---|
| `note-choice-unrated` | Sans note |
| `note-choice-at-least-1` | Au moins 1 étoile |
| `note-choice-at-least-2` | Au moins 2 étoiles |
| `note-choice-at-least-3` | Au moins 3 étoiles |
| `note-choice-at-least-4` | Au moins 4 étoiles |
| `note-choice-at-least-5` | Au moins 5 étoiles |
| `note-choice-review` | À vérifier |

Choisir une rangée remplace la vue courante. Le compte à côté de la rangée compte les photos de la bibliothèque dont la note affichée qualifie, pas le sous-ensemble déjà filtré par une autre vue.

## Barre

Identifiants `note-filter-bar` et `note-filter-clear`.

- « Filtre : Sans note · n photos sur N »
- « Filtre : Au moins n étoiles · n photos sur N »
- Bouton « Retirer le filtre »

n photos utilise le singulier « 1 photo » lorsque n vaut 1. N est le nombre de photos de la bibliothèque affichée.

## Sélection

Changer de choix ou entrer dans la vue : la photo principale reste si elle est encore affichée, sinon la sélection est vide. La vue agrandie et la comparaison se ferment, comme pour les autres changements de vue.

Noter ou effacer pendant le filtre : la sélection garde l'intersection, dans l'ordre affiché. Rien n'est ajouté. Une action de groupe vise cette sélection.

## Ce que le filtre ne dit pas

Il ne dit pas que le fichier a été modifié. Il ne crée pas de collection. Il ne survit pas au relancement.
