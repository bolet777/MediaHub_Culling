# Data Model: Notation par étoiles

Modèle de `specs/018-star-rating`. La spécification nomme la **note**. Ici, les noms de champs sont ceux que les tâches citent.

Une note est un fait `cull_`. Elle n'est pas une décision, pas une ligne `src_`, pas un résultat `ai_`.

## 1. Valeur

### `PhotoRating` (`CullingCore`)

| Champ | Contrainte |
|---|---|
| `PhotoRating.value` | entier requis, seulement 1, 2, 3, 4 ou 5 |

Il n'existe pas de valeur 0. L'absence de note n'est pas un `PhotoRating`.

### `RatingChange`

| Champ | Contrainte |
|---|---|
| `RatingChange.photoID` | identifiant de photo requis |
| `RatingChange.stars` | `PhotoRating` ou l'absence. L'absence demande l'effacement (suppression de la ligne). Une valeur présente est `PhotoRating.value` |

### `PreviousRating`

Relevé dans la transaction, avant l'écriture, seulement pour les photos dont la note change.

| Champ | Contrainte |
|---|---|
| `PreviousRating.photoID` | identifiant de photo requis, le même rôle que `RatingChange.photoID` |
| `PreviousRating.stars` | `PhotoRating` ou l'absence, le même sens que `RatingChange.stars` |

## 2. Table `cull_rating`

Migration `v10-cull-rating`, enregistrée après `v9-src-root-hidden`. Elle crée cette table et rien d'autre. Elle ne modifie pas `cull_decision`.

| Champ | Contrainte |
|---|---|
| `cull_rating.asset_id` | entier, clé primaire, requis, une ligne par photo. Pas de clé étrangère : supprimer la photo ne détruit pas la note et ne la bloque pas. L'identifiant n'est jamais réattribué, donc une ligne orpheline ne se rattache pas à un autre fichier |
| `cull_rating.stars` | entier requis, le même ensemble que `PhotoRating.value` : 1, 2, 3, 4 ou 5. Le schéma refuse 0, une valeur hors de cet ensemble, et l'absence |
| `cull_rating.updated_at` | nombre requis, instant de l'écriture. Il ne change pas quand l'état demandé est déjà celui de la ligne, ni quand l'effacement est demandé et qu'il n'y a pas de ligne |

« Sans note » = aucune ligne pour cet `asset_id`.

Contexte de chemin (`lib_id`, `rel_path`) : absent. Voir `research.md`, section 1.

## 3. Écritures

```text
setRating(stars: PhotoRating?, photoID, at) -> changed | unchanged | photoNotFound
setRatings([RatingChange], at) -> GroupRatingResult
```

`GroupRatingResult` : `changed`, `unchanged`, `missing` (identifiants, ordre de l'entrée, sans doublon), `previous` (`PreviousRating` des seules photos de `changed`).

Règles :

- Une seule transaction pour `setRatings`. Une erreur au milieu n'écrit aucune ligne et ne change aucun `cull_rating.updated_at`.
- Entrée vide : rien, pas d'erreur. Doublon de `RatingChange.photoID` : la première occurrence l'emporte.
- Photo absente de `src_asset` : `photoNotFound` ou `missing`, sans erreur, les autres photos de `setRatings` sont écrites.
- État déjà enregistré : `unchanged`. La ligne, ou son absence, et `cull_rating.updated_at` restent.
- Effacement : `DELETE` de la seule ligne de cette photo.
- Pose ou remplacement : `INSERT` ou remplacement de `cull_rating.stars` et `cull_rating.updated_at` pour cet `cull_rating.asset_id`.
- Aucune de ces fonctions n'écrit `cull_decision`, `cull_member`, les tables `src_`, `ai_technical`, ni un fichier.
- `setDecision` et `setDecisions` n'écrivent pas `cull_rating`.
- `setRating` d'une photo et `setRatings` d'une seule photo produisent la même ligne.

## 4. Lecture

L'observation de la bibliothèque affichée publie l'association identifiant de photo → `PhotoRating` pour les photos qui existent encore dans cette bibliothèque. Une ligne orpheline n'est pas publiée et n'est pas réattribuée. L'interface affiche le dictionnaire observé, pas une copie optimiste.

## 5. Résumé de groupe (`CullingMedia`, pur)

`GroupRatingSummary.make(ids:ratings:)` :

| Champ | Sens |
|---|---|
| `counts` | nombre de photos par note présente, plus le nombre sans note |
| `total` | taille de la cible |
| `isUniform` | un seul état |
| `uniformRating` | la note commune si l'état est uniforme ; l'absence commune est « Sans note » |

Une photo absente du dictionnaire compte « Sans note ». Le calcul est proportionnel à la cible, pas à la bibliothèque.

Phrase mixte, seulement si l'état n'est pas uniforme : `Notes variées : ` puis les comptes non nuls, de 5 étoiles vers 1 étoile, puis `sans note`, séparés par ` · `, sous la forme `5 étoiles : 2`. Le singulier `1 étoile` est réservé à la valeur 1. Le compte de photos reste un nombre.

## 6. Annulation en mémoire

Un seul niveau, déjà porté par `decisionRevision` et `UndoManager`. Le compteur augmente à chaque écriture réussie de décision ou de note, y compris un rétablissement. L'annulation enregistrée porte la révision d'après son écriture. Si la révision a changé, rien n'est écrit.

Le souvenir distingue une décision d'une note. Rétablir une note rappelle `setRatings` avec les `PreviousRating`. Rétablir une décision ne lit pas `cull_rating`.

Une note d'une seule photo augmente le compteur, retire l'annulation de groupe encore proposée, et n'en enregistre pas une nouvelle.

## 7. Ce qui ne change pas

- `cull_decision` : colonnes, sens de l'absence de ligne, avance après Conserver, À revoir et Rejeter, jamais après « Sans décision ».
- Les règles de collection. Aucune version de règle, aucun mot nouveau.
- Le rapprochement : la note est une donnée de la personne. Même `asset_id`, même ligne. Deux notes différentes se choisissent avant l'écriture. Défaire restitue les lignes, ou refuse si la note a changé depuis. Les champs ajoutés à la preuve (`ratingChoice`, `finalRating`, notes déplacées) sont optionnels. La version de preuve reste 1. Pas de `lib_id`, pas de `rel_path`.
- L'identité : même identifiant, même note ; nouvel identifiant sans rattachement, « Sans note ». Une note n'est pas laissée sur un identifiant supprimé.
