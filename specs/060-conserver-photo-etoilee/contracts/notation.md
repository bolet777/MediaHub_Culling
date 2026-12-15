# Contrat: geste de notation

## Attribution de 1 à 5

`assignStars` est appelé par `rate` et, pour un groupe, par `rateGroup`. Il n'est pas appelé par l'affichage, par `decide`, par `setRating`, par `clearRating`, par `releaseRatings`, ni par `recordReadRatings`.

Une photo, ou le groupe, dans une seule transaction :

1. écrire la note comme aujourd'hui, y compris le rapprochement de note ;
2. si la décision est absente ou `maybe`, écrire `keep` ;
3. si la photo n'existe plus, n'écrire ni note ni décision.

Le résultat de note (`changed`, `unchanged`, `photoNotFound`) reste celui de l'écriture de note. La file d'écriture de note reçoit le même résultat qu'aujourd'hui. Aucune file `PickLabel` n'est armée. La sélection ne change pas.

## Groupe

Les identifiants sont ceux de `actionTargetPhotoIDs()`, copiés au déclenchement, comme aujourd'hui. Les doublons suivent la règle actuelle (le premier gagne).

L'annulation enregistrée contient les notes d'avant des photos dont la note a changé, et les décisions d'avant des photos dont la décision a changé. Elle est refusée si une écriture ultérieure a fait avancer `decisionRevision`. Sinon, notes et décisions reviennent dans une transaction. Une décision courante autre que `keep` n'est pas remplacée.

Un retrait d'étoiles groupé n'ajoute aucune décision à cette annulation.

## Une seule photo

Pas d'annulation nouvelle. La décision posée se modifie avec les commandes de décision déjà livrées.
