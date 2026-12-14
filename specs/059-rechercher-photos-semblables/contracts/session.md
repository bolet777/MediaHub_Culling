# Contrat de session, concurrence et invalidation

## Propriété de la référence

`SimilarPhotoSearchController` possède une `SimilarPhotoReference` immuable tant que la session est active. Ni `SelectionState`, ni la photo principale, ni la navigation dans les résultats ne peuvent la remplacer.

Une nouvelle commande contextuelle crée une nouvelle génération et une nouvelle référence. L’ancienne session ne peut plus publier.

## Génération

- Toute demande de classement reçoit un entier strictement croissant.
- Un seul `WorkScope` est courant.
- Une fin asynchrone publie uniquement si sa génération égale la dernière génération, si la session est toujours active et si la bibliothèque courante concorde.
- L’annulation est coopérative, mais la garde de publication reste obligatoire : une tâche qui ignore ou reçoit tard l’annulation ne peut rien publier.

## Événements et effets

| Événement | Référence | Travail | Résultat/pastille |
|---|---|---|---|
| Commande sur une vignette | remplacée par la vignette cliquée | ancien annulé, nouvelle génération | pastille nouvelle |
| Changement de filtre ou de vue | inchangée | reclasse un nouveau snapshot avec le même vecteur | résultat remplacé si génération courante |
| Changement de sélection | inchangée | aucun reclassement par lui-même | résultat inchangé |
| Retrait de la pastille | supprimée | annulé, génération invalidée | résultat retiré, vue filtrée normale |
| Recherche texte validée | supprimée avant encodage texte | annulé | pastille photo retirée |
| Changement de bibliothèque | supprimée | annulé, cache/session invalidés selon les règles existantes | aucune pastille dans la nouvelle bibliothèque |
| Fermeture de l’application | supprimée | annulé | rien de persistant |
| Index enrichi en arrière-plan | inchangée | aucun rafraîchissement automatique requis en V1 | résultat figé jusqu’à un filtre ou une nouvelle commande |

## Exclusion mutuelle

L’état observable de l’application admet :

```text
none | contentText | similarPhoto
```

Il n’admet pas `contentText + similarPhoto`.

Ordre de bascule vers la photo :

1. invalider et retirer la session texte ;
2. conserver la vue et les filtres non textuels ;
3. résoudre la vignette cliquée ;
4. construire le snapshot complet de cette vue filtrée ;
5. classer.

Ordre de bascule vers le texte :

1. invalider et retirer la session photo ;
2. conserver la vue et les filtres non textuels ;
3. encoder la description ;
4. classer.

## Référence ou candidate périmée

- Référence non servie au départ : `referenceNeedsAnalysis`, aucun travail de classement.
- Référence remplacée pendant le calcul : résultat abandonné ; la session indique que la référence doit être analysée de nouveau ou se termine si le contexte a changé.
- Candidate remplacée : `ContentRanking` l’exclut par la règle de service ; elle contribue à la couverture partielle.
- Espace actif changé : session abandonnée ; jamais de conversion ou mélange d’espaces.

## Fil principal

Sur le fil principal :

- capture de l’identité cliquée ;
- transitions d’état ;
- publication finale ;
- recomposition de la galerie.

Hors du fil principal :

- ouverture/lecture du corpus si nécessaire ;
- décodage du vecteur servi ;
- construction des lignes autorisées ;
- `ExactScan.topK` ;
- préparation du résultat.

Les tests asynchrones utilisent des barrières/continuations contrôlées et des attentes bornées, jamais une pause arbitraire.

## Erreurs

Les couches `CullingCore` et `CullingMedia` renvoient des codes structurés. Seule l’application les traduit. Une erreur d’une génération ancienne est ignorée comme son résultat ; elle ne remplace jamais l’état courant.
