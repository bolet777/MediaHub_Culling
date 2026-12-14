# Contrat : portée, référence, éligibilité et classement

## Ordre obligatoire des opérations

1. Terminer une éventuelle recherche texte, sans retirer la vue ni les autres filtres.
2. Construire la vue courante : bibliothèque, collection, personne, période, note ou règle.
3. Appliquer tous les filtres combinables courants.
4. Construire les `BrowseEntry` selon les règles JPEG+DNG existantes.
5. Retirer l’entrée dont l’identité égale la référence.
6. Vérifier l’éligibilité de chaque candidate avec les règles de service existantes.
7. Classer exactement et conserver les 30 premières.

Une page ou une fenêtre de résultats texte n’intervient jamais aux étapes 2 à 7. Une entrée exclue aux étapes 2 ou 3 n’est jamais ramenée pour compléter les 30.

## Référence

- L’identité vient de la cellule sur laquelle le clic droit a ouvert le menu.
- La sélection simple, multiple et principale n’intervient pas.
- Le vecteur est celui que `servedEmbeddingRecord` sert dans l’espace actif au déclenchement.
- Pour un couple groupé, l’identité et le vecteur sont ceux du JPEG.
- Pour un DNG affiché séparément, aucun vecteur JPEG voisin n’est transféré : si le DNG n’a pas de vecteur propre servi, la commande mène à `referenceNeedsAnalysis`.
- La référence est exclue par identité avant le calcul de couverture et ne peut donc ni recevoir un rang ni être comptée comme candidate non analysée.

## Éligibilité des candidates

Une candidate est éligible si et seulement si la règle existante `servedEmbeddingRecord` l’accepte dans le même espace actif que la référence et si une ligne correspondante existe dans le corpus.

| Cas | Résultat |
|---|---|
| Vecteur valide, espace actif, liaison concordante | éligible |
| Vecteur d’un autre espace ou ancienne recette seulement | non éligible |
| Liaison taille/date/chemin devenue différente | non éligible, périmée |
| État pending, inProgress, failed ou unsupported | non éligible avec la raison existante |
| Photo momentanément indisponible mais liaison encore concordante | éligible, état d’indisponibilité conservé dans la galerie |
| Couple groupé | une candidate, vecteur JPEG, provenance `jpegOfCouple` |
| DNG d’un couple affiché séparément | non éligible, aucun score copié du JPEG |

## Classement

- Requête : vecteur d’image figé de la référence, déjà normalisé dans l’espace actif.
- Calcul : `ExactScan.topK` sur les lignes autorisées du corpus existant.
- Ordre : score interne décroissant ; égalités selon le départage stable existant par chemin puis identité.
- Coupe : `min(30, nombre de candidates éligibles)`.
- Présentation : rang implicite par position ; aucun score, pourcentage, seuil, atténuation weak-match ou pagination.

Le calcul ne charge ni tokenizer ni encodeur de texte. Il n’écrit pas de vecteur.

## Couverture

`T` est le nombre de candidates après retrait de la référence. `E` est le nombre de candidates éligibles. `k = min(E, 30)`.

Invariant : `E + Σ non-éligibles = T`.

- `E = T` : comparaison complète dans le périmètre filtré.
- `0 < E < T` : résultat classé et mention « seules les photos déjà analysées sont comparées ».
- `E = 0` : état explicite « aucune autre photo déjà analysée à comparer ».

La limite de 30 n’est pas un index partiel : la couverture décrit les candidates analysées, tandis que `shown` décrit la coupe d’affichage.

## Revalidation

Avant publication :

1. la génération doit être courante ;
2. la bibliothèque doit être celle de la référence ;
3. l’espace actif doit être celui de la référence ;
4. la référence doit encore être servie avec la même liaison source ;
5. chaque candidate doit avoir été évaluée par les règles de service courantes.

Si l’un des quatre premiers contrôles échoue, aucun résultat de ce calcul n’est publié.
