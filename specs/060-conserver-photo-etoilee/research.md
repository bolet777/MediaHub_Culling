# Research: Conserver une photo étoilée

## 1. Où brancher la règle

`decide()` avance lorsque « Avance automatique » est activée et programme l'écriture `digiKam:PickLabel`. Le geste de notation est `AppModel.rate` / `rateGroup`. Une seule photo n'enregistre pas d'annulation. Le groupe en enregistre une, refusée si `decisionRevision` a bougé.

**Décision** : une méthode de catalogue appelée seulement depuis `rate` et `rateGroup` lorsque le nombre est 1 à 5. `setRating`, `clearRating`, `releaseRatings` et `recordReadRatings` restent sans décision. `decide()` n'est pas appelé. `schedulePickWrites` n'est pas appelé.

## 2. Même transaction

`applyRating` et `applyDecision` s'exécutent déjà sans transaction propre. Les envelopper dans un seul `pool.write` annule les deux si l'un échoue. `setRating` public ne change pas : le test d'indépendance note / décision reste vrai pour tout appelant autre que le geste.

Rechoisir le même nombre renvoie `unchanged` pour la note et peut quand même écrire « Conservée ».

## 3. Annulation de groupe

`PendingGroupUndo.rating` garde les notes d'avant et, en plus, les décisions réellement changées par ce geste (`nil` ou « À revoir »). La restauration est une transaction. Une décision qui n'est plus « Conservée » au moment du retour n'est pas réécrite. Si `decisionRevision` a changé, l'annulation entière est refusée, comme aujourd'hui.

Le retrait groupé ne passe pas par cette méthode : il ne produit pas de décisions à rétablir.

## 4. Note effective pour le rattrapage

`ExternalRatingRules.display` sert déjà l'affichage. Pour le décompte :

- une ligne `cull_rating` de 1 à 5 est connue, même si le fichier contredit ;
- un effacement `cull_rating_clear` sans note locale n'est pas une note de 1 à 5 ;
- sinon, le jeton externe certain `stars:N` sans revue ni échec de lecture compte ;
- rejeté, invalide, contradictoire, illisible ou non pris en charge, sans note locale, est ignoré.

Seule l'absence de ligne `cull_decision` est admissible. « À revoir » a une ligne : elle est exclue.

Les bibliothèques visibles sont `src_root.hidden = 0`. Le décompte et l'écriture relisent ce critère. L'écriture n'utilise pas la liste montrée dans l'alerte.

## 5. Pas d'écriture PickLabel

Poser la décision locale sans toucher `cull_pick_sync` laisse le rapprochement existant décider à la prochaine lecture. Une absence de champ ne retire pas une décision déjà posée (`PickSyncRules.first`). Aucune file d'écriture n'est armée, donc aucune autorisation n'est demandée. L'écriture de note lancée par `rate` / `rateGroup` reste celle d'aujourd'hui.

## 6. Commande

Menu Fichier, « Conserver les photos déjà étoilées… ». Alerte modale : le texte, puis une ligne par bibliothèque visible. Si le total est zéro, un seul bouton OK et aucune écriture. Sinon « Conserver » et « Annuler ». Rien dans `start()` ni dans les scripts d'installation.
