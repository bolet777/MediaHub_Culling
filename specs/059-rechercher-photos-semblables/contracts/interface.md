# Contrat d’interface : Rechercher des photos semblables

Tous les textes suivent le catalogue fr/en via `L10n`. Les formulations françaises ci-dessous fixent le sens ; les clés et traductions exactes sont validées avec le glossaire existant.

## Menu contextuel

- Disponible au clic droit sur une vignette de grille ou de liste.
- Libellé : « Rechercher des photos semblables ».
- La cible est la vignette sous le clic. Le menu ne décrit pas ni ne modifie la sélection.
- Déclencher la commande n’ajoute aucune photo à la sélection et ne lance aucune analyse.

## Pastille

- Forme : « Semblables à : [nom de fichier] ».
- Le nom est celui figé au déclenchement ; les règles existantes d’élision visuelle s’appliquent aux noms longs, avec le nom complet accessible.
- La pastille reste présente pendant le calcul et le résultat.
- La retirer termine la session, restaure l’ordre normal et conserve la vue et tous les autres filtres.
- « Tout effacer » la retire avec les autres filtres selon le comportement existant.

## États visibles

| État | Information obligatoire | Action |
|---|---|---|
| Résolution/classement | « Recherche de photos semblables… » ou équivalent non bloquant | aucune |
| Résultat complet | nombre d’entrées montrées, sans score | retirer la pastille |
| Index partiel | « Seules les photos déjà analysées sont comparées. » en plus du résultat | ouvrir le parcours d’analyse si déjà prévu par le chrome |
| Aucune candidate analysée | « Aucune autre photo déjà analysée à comparer. » | ouvrir l’analyse existante |
| Référence sans vecteur valide | « Cette photo doit d’abord être analysée. » | « Ouvrir l’analyse » |
| Erreur | raison localisée et action sûre | fermer ou réessayer la commande |

« Ouvrir l’analyse » affiche le parcours d’analyse de contenu existant. Cette action ne lance ni analyse individuelle ni analyse de bibliothèque.

## Galerie

- Montre au plus 30 entrées, sans la référence.
- Aucun score, pourcentage, badge de confiance, message weak-match ou bouton « Afficher davantage ».
- Sélection, décisions, notes, clavier, aperçu, vue agrandie, comparaison et glisser-déposer fonctionnent comme sur toute autre galerie.
- Ces interactions ne changent pas la référence.
- Un changement de filtre peut remplacer les résultats, mais la pastille conserve le même nom et la même identité de référence.

## Recherche texte

- Lancer la recherche par photo retire la pastille et le résultat de recherche texte avant de construire les candidates.
- Lancer ou valider une recherche texte retire la pastille et le résultat par photo avant l’encodage du texte.
- Aucun écran ne montre simultanément « Contenu : … » et « Semblables à : … ».

## Tri

- La proximité est l’ordre de session par défaut.
- Si les choix de tri par chemin restent accessibles, ils réordonnent uniquement les mêmes entrées du résultat ; revenir à proximité restaure leur rang.
- La préférence persistante de tri de bibliothèque n’est jamais modifiée.
- À la fin de la session, le tri normal de la vue revient.

## Accessibilité

- Le menu annonce son action et la vignette cible par le contexte AppKit normal.
- La pastille expose le nom complet de la référence et une action de retrait.
- Les messages de couverture ne reposent pas sur la couleur.
- Une publication de résultat ne déplace pas le focus vers la pastille ni vers la ligne d’état.
- Aucun rang numérique n’est requis dans le libellé d’une vignette ; l’ordre de navigation suit l’ordre visible.

## Localisation et vocabulaire

- Nouvelles clés françaises et anglaises dans `Localizable.xcstrings`.
- Aucun littéral visible dans `CullingCore`, `CullingMedia`, `PhotoGrid` ou les vues.
- « Semblable » décrit une proximité, jamais une identité ni une certitude.
- Aucun nombre de similarité n’est formaté ou transmis au composant d’interface.
