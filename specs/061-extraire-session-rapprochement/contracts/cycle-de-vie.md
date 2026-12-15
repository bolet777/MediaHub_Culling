# Contrat : cycle de vie de `RelocationModel`

## Création

- L’application crée au plus un modèle de rapprochement avec le catalogue qu’elle a ouvert.
- Le modèle commence sans bibliothèque active, sans tâche et sans subscription.
- Une erreur d’ouverture du catalogue ne crée pas une session partiellement utilisable.

## Activation

`activate(libraryID)` :

1. termine le contexte précédent s’il existe ;
2. renouvelle la génération ;
3. remet l’état de session aux valeurs initiales ;
4. installe la subscription d’aperçu avec les limites de première page ;
5. calcule les propositions de la bibliothèque active.

Une relance de la même bibliothèque crée aussi une nouvelle génération ; un ancien résultat de cette bibliothèque ne peut donc pas revenir.

## Entrée d’une découverte

`discoveryCompleted(summary, libraryID)` n’agit que pour la bibliothèque et la génération actives :

- publie le même avis qu’aujourd’hui ;
- relance le calcul des propositions ;
- ne déclenche aucune lecture de contenu ni écriture de fichier.

Un résultat d’une découverte annulée, périmée ou d’une autre bibliothèque est ignoré.

## Feuille

- Ouvrir remet les pages aux tailles initiales, abandonne tout brouillon antérieur et recharge les propositions.
- Fermer abandonne brouillon, recherche, demande d’annulation et refus d’interface.
- Fermer ne supprime ni historique, ni veto, ni départ du catalogue.
- Le focus de grille est demandé après fermeture selon le contrat de façade.

## Travail asynchrone

Chaque tâche capture :

- la bibliothèque active ;
- la génération active ;
- les limites de page demandées.

Avant publication, elle vérifie :

- absence d’annulation ;
- même bibliothèque ;
- même génération.

Si une vérification échoue, elle ne publie rien et ne demande aucun effet à l’application.

## Subscription

- Une seule subscription d’aperçu est active.
- Elle est remplacée lorsque les limites observées changent.
- Son rappel vérifie bibliothèque et génération.
- Elle est libérée avant changement de contexte et à l’arrêt.

## Terminaison

`deactivate()` :

- renouvelle la génération ;
- annule et oublie la tâche ;
- libère la subscription ;
- ferme la feuille ;
- efface avis, aperçu, propositions, brouillon, recherche et pages ;
- ne modifie pas le catalogue.

`shutDown()` applique au moins les mêmes garanties et ne laisse aucune ressource active.

## Résultats attendus

- Zéro publication tardive dans une autre session.
- Zéro écriture provoquée par une fermeture ou un changement de bibliothèque.
- Zéro état propre au rapprochement conservé dans `AppModel`.
