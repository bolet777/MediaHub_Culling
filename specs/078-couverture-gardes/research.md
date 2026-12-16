# Research : Couvrir les deux gardes des files d'écriture

## 1. `writtenIdentity` (076)

La porte `PickSyncRules.writeGate` reçoit deux preuves que le fichier est bien celui qu'on attend :

- `identityMatches` : la taille et la date du fichier valent celles du catalogue ;
- `ownWrite` : elles valent l'identité que la file vient de produire.

Après une écriture réussie, `notePickWritten` reçoit une adoption qui met à jour la taille et la date du catalogue. `identityMatches` suffit alors, et `ownWrite` ne sert pas. C'est pourquoi le test de 076 ne voyait rien.

`ownWrite` sert quand le catalogue n'a pas adopté le fichier écrit :

- l'observateur de fichiers ne rend rien (`stat` échoue, ou ce n'est pas un fichier régulier) : l'adoption est absente ;
- l'époque a bougé pendant l'écriture : le coordinateur sort avant `notePickWritten`.

Le premier cas est déterministe : `AppModel.fileObserver` est remplaçable. Le test utilise un observateur qui ne rend aucune observation. Sans la garde, la porte voit dans le fichier une décision explicite égale à la base, sans identité reconnue, et répond `externalChange`.

## 2. `inFlight` (077)

`KeywordFileWrite.ecrire` est idempotente : si le mot-clé est déjà dans le fichier, elle rend `success(unchanged: true)` sans écrire. Le fichier ne montre donc pas de double écriture. C'est pourquoi le test de 077 ne voyait rien.

La différence se voit dans le bilan :

- la première passe écrit a et se suspend pendant l'écriture du fichier ;
- la seconde passe, lancée dans le même tour, traite a puis b.

Avec la garde, la seconde passe saute a et compte « 1 écrits ». Sans elle, elle compte a et b : « 2 écrits ». L'ordre est déterministe : les deux tâches sont créées dans le même tour du fil principal, et la première atteint sa suspension avant que la seconde démarre.
