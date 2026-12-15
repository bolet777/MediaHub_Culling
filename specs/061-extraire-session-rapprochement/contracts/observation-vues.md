# Contrat : observation des vues de rapprochement

## Vues concernées

- `RelocationSheet`
- `RelocationProposalGroupView`
- `RelocationAttachPanel`
- `RelocationSearchPanel`
- `RelocationBanner`
- `RelocationProposalBanner`
- `RelocationSidebarRow`

Chacune reçoit `RelocationModel` et l’observe directement pour son état et ses actions de rapprochement.

## Présentation de la feuille

`LibraryWindow` peut observer `AppModel` pour la fenêtre générale. Pour la feuille :

- la condition de présentation vient de `RelocationModel` ;
- le contenu reçoit le même objet ;
- la fermeture interactive appelle l’action de fermeture du sous-modèle ;
- aucun miroir durable de `isRelocationSheetPresented` n’existe dans `AppModel`.

## État visible

Les vues lisent dans le sous-modèle :

- avis et visibilité des bannières ;
- aperçu, totaux et listes ;
- propositions et candidats ;
- pages et actions « Afficher davantage » ;
- recherche ;
- brouillon et choix ;
- demande/refus d’annulation ;
- disponibilité des gestes.

Elles ne lisent pas ces valeurs dans `AppModel` et ne les recopient pas dans un état local, sauf l’état purement visuel déjà présent du champ de recherche et des dialogues SwiftUI.

## Actions

Les actions utilisateur appellent le sous-modèle :

- ouvrir/fermer ;
- charger davantage ;
- examiner, choisir, confirmer, refuser ;
- ouvrir/mettre à jour/annuler la recherche ;
- demander/confirmer/annuler un undo ;
- fermer un avis ;
- utiliser un volume ou retirer quand même.

Une vue ne contourne pas le sous-modèle pour appeler directement le catalogue ou modifier `AppModel`.

## Invariance de présentation

- Même structure, dimensions minimales, ordre, libellés, aides et accessibilité.
- Même priorité d’Échap : annuler le panneau interne avant de fermer la feuille.
- Même bouton par défaut prudent pour les confirmations.
- Aucun nouveau texte visible, donc aucune nouvelle clé de localisation.

## Vérification finale

- Recherche structurelle : aucune des vues listées ne déclare `@ObservedObject var model: AppModel`.
- Les tests de fenêtre existants montent `LibraryWindow` et retrouvent la même feuille.
- Les tests métier accèdent au sous-modèle uniquement pour l’état propre au rapprochement ; les assertions sur catalogue, fichiers, textes et géométrie restent inchangées.
