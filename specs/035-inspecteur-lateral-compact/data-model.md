# Modèle : Inspecteur latéral compact

Aucun schéma, aucune migration, aucune préférence. Les entités décrivent l’affichage. Les mots-clés, les personnes, les appartenances et les indicateurs restent ceux déjà lus.

Les noms de champs ci-dessous sont la source des contraintes. Une tâche qui les réalise les cite tels quels.

## EtatDepliage

Mémoire de la fenêtre, pas de la photo. Elle survit au masquage de la colonne quand aucune photo n’est sélectionnée. Perdue à la fin du processus. Défaut au lancement : les cinq champs sont faux.

| Champ | Contrainte |
|---|---|
| `technicalOpen` | booléen, défaut faux, indépendant des quatre autres |
| `keywordsOpen` | booléen, défaut faux, indépendant des quatre autres |
| `collectionsOpen` | booléen, défaut faux, indépendant des quatre autres |
| `peopleOpen` | booléen, défaut faux, indépendant des quatre autres |
| `calculationDetailsOpen` | booléen, défaut faux, indépendant des quatre autres. Rester à sa valeur quand `technicalOpen` passe à faux |

Changer un champ ne modifie pas la sélection, la décision, la note, les appartenances, les mots-clés, les personnes, ni un fichier.

`collectionsOpen` n’est pas affiché quand aucune photo n’est sélectionnée ou quand au moins deux photos le sont. Sa valeur est conservée pour le retour à une seule photo.

## ResumeMotsCles

Calculé seulement pour l’en-tête fermé d’une photo qui a des mots-clés affichés. L’ordre d’entrée est l’ordre déjà affiché. La vue tronque une pastille trop large ; ce modèle ne coupe pas le texte.

| Champ | Contrainte |
|---|---|
| `visibleCount` | entier ≥ 0. Au moins 1 si le total affiché T est ≥ 1 |
| `hiddenCount` | entier ≥ 0 |

Invariant, section fermée et T ≥ 1 : `visibleCount + hiddenCount = T`. `hiddenCount` ≥ 1 si et seulement si la pastille « +N » est présente, et N égale `hiddenCount`. Si T = 1, `visibleCount` = 1 et `hiddenCount` = 0, même si la pastille dépasse la largeur.

Section ouverte, ou T = 0 : ce résumé n’est pas sur l’en-tête.

## CompteurCollections

Affiché sur l’en-tête Collections, ouvert ou fermé, seulement quand la section d’une seule photo est présente.

| Champ | Contrainte |
|---|---|
| `count` | entier ≥ 0, égal au nombre de collections manuelles qui contiennent la photo. Une collection intelligente ne compte pas |

## CompteurPersonnes

Affiché sur l’en-tête Personnes, ouvert ou fermé, seulement quand la lecture de cette photo est terminée avec des noms, ou terminée sans nom et sans réserve d’incomplétude.

| Champ | Contrainte |
|---|---|
| `count` | entier ≥ 0, égal au nombre de personnes nommées de la photo. Pas affiché pour une lecture à venir, non lue, ou vide mais incomplète |

## StatutLecture

Remplace pastilles et compteur sur l’en-tête fermé quand un vide ou un zéro serait faux. Une seule ligne, tronquée par la vue si elle dépasse. Le contenu ouvert garde la même phrase.

| Champ | Contrainte |
|---|---|
| `text` | chaîne non vide, égale à une phrase déjà produite pour cet état par les textes de mots-clés ou de personnes. Pas une phrase nouvelle. Jamais « Aucun mot-clé », « Dans aucune collection. » ni « Aucune personne inscrite » sur l’en-tête fermé |

« Aucun mot-clé » sans réserve et « Aucune personne inscrite » ne sont pas un `StatutLecture` de l’en-tête fermé : le premier laisse la ligne sans résumé, la seconde est `CompteurPersonnes.count` = 0. « Dans aucune collection. » n’est jamais un statut d’en-tête : c’est `CompteurCollections.count` = 0.

## MarqueAvertissement

| Champ | Contrainte |
|---|---|
| `visible` | booléen, défaut faux. Vrai seulement si des pastilles ou un compteur sont sur la ligne et qu’un avis, une anomalie, un visage sans nom ou une région invalide existe déjà pour cette photo. Ne remplace pas le résumé. Faux quand `StatutLecture.text` occupe déjà la ligne |

Le libellé accessible de la marque reprend le texte d’avis déjà écrit. Il n’en rédige pas un autre.

## Transitions

| Geste | Effet sur l’état | Effet interdit |
|---|---|---|
| Chevron ou titre | inverse le booléen de cette section | écrire, filtrer, ouvrir le menu, changer la sélection |
| « +N » | `keywordsOpen` devient vrai | filtrer, ouvrir un ajout |
| « + » des collections | aucun champ | déplier ou replier |
| Pastille, nom, retrait, lecture, annulation | aucun champ | déplier ou replier |
| Changement de photo | les cinq booléens restent | réutiliser le résumé de la photo quittée |
| Relancement | les cinq booléens redeviennent faux | relire un état enregistré |
| Fin de lecture de la photo affichée | les booléens restent | le résumé peut passer d’un statut aux pastilles ou au compteur |
