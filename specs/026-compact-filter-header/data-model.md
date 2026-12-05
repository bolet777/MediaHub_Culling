# Modèle — En-tête compact de la grille

Aucun schéma, aucune migration, aucune préférence nouvelle. `FilterCriteria` et les règles de collection ne changent pas de forme.

## Critères appliqués

`filters` dans `AppModel`, déjà là.

| Champ | Rôle |
|---|---|
| `decisions` | Ensemble. Vide = pas de critère. |
| `stars` | Un choix ou rien. |
| `keyword` | Un chemin ou rien. |
| `name` | Texte normalisé. Hors brouillon. |
| `formats` | Ensemble. Vide = pas de critère. |

Les pastilles et le badge lisent uniquement cet objet, via `filterChips`. Le badge est le nombre de pastilles, masqué à zéro.

## Brouillon

Présent seulement pendant une session de panneau.

| Champ | Rôle |
|---|---|
| `decisions` | Copie modifiable. |
| `stars` | Copie modifiable. |
| `keyword` | Copie modifiable. La résolution catalogue n’a pas encore eu lieu. |
| `formats` | Copie modifiable. |

Identique aux critères appliqués lorsque ces quatre champs coïncident. Le nom appliqué ne participe pas à la comparaison.

Session :

| État | Signification |
|---|---|
| Absente | Panneau fermé, rien à retrouver. |
| Ouverte | Le panneau montre le brouillon. |
| Tenue | Le brouillon existe encore, la surface est couverte par le dialogue, la feuille de nom, ou masquée par la vue agrandie ou la comparaison. |

## Dialogue d’enregistrement

Un seul état : le dialogue est affiché ou non. Il n’est pas une collection. La feuille de nom reste `collectionDraft`.

Les deux ne sont pas affichés ensemble. Le dialogue se ferme avant d’ouvrir la feuille.

## Transitions

Départ commun : une session ouverte, un brouillon, des critères appliqués.

| Geste | Critères appliqués | Brouillon | Surface |
|---|---|---|---|
| Modifier une section | Inchangés | Modifié | Reste ouverte |
| Appliquer, résolution réussie ou sans mot-clé nouveau | Quatre champs remplacés, nom gardé | Session absente | Fermée, focus grille |
| Appliquer, résolution du mot-clé en échec | Inchangés | Inchangé | Reste ouverte, erreur non modale |
| Fermer, Échap du panneau, second clic sur Filtres, clic sur le voile | Inchangés | Session absente | Fermée, focus sur Filtres |
| Retirer une pastille, Tout effacer | L’effet immédiat actuel | Session absente | Fermée. L’effet n’est pas réécrit ensuite |
| Utiliser la recherche | Le nom change tout de suite | Session absente | Fermée. Le nom déjà écrit reste |
| Enregistrer, brouillon identique ou session absente | Inchangés | Inchangé | Feuille de nom actuelle |
| Enregistrer, brouillon différent | Inchangés | Inchangé, session tenue | Dialogue |
| Appliquer puis enregistrer, combinaison enregistrable | Comme Appliquer | Session absente | Feuille de nom sur les critères nouveaux |
| Appliquer puis enregistrer, combinaison refusée | Comme Appliquer | Session absente | Pas de feuille |
| Annuler la feuille après Appliquer puis enregistrer | Restent les critères appliqués | Session absente | Pas de collection |
| Enregistrer les critères appliqués | Inchangés | Tenu | Feuille de nom sur les critères déjà appliqués |
| Annuler cette feuille | Inchangés | Réaffiché | Panneau rouvert |
| Annuler le dialogue, ou Échap sur le dialogue | Inchangés | Inchangé | Panneau rouvert |
| Enregistrement réussi | `discardFilters`, comme aujourd’hui | Session absente | La collection devient la vue. Le brouillon ne revient pas |
| Changement de bibliothèque, relancement, remise à zéro de la barre | Remis à zéro comme aujourd’hui | Session absente | Dialogue fermé |

« Tout effacer » et le retrait d’une pastille passent par les fonctions actuelles. Elles vident la session après leur effet, sans rappeler « Appliquer ».

## Ce qui ne bouge pas

- Vue courante : bibliothèque, collection, personne, période, note latérale, mot-clé ordinaire.
- `combinationToSave` et `canSaveCollection` lisent les critères appliqués, jamais le brouillon.
- Ordre des photos : chemin relatif. Densité : largeur de la fenêtre.
- Étoiles de la barre et filtre de note de la barre latérale : deux états.
- Mot-clé du brouillon et filtre par mot-clé ordinaire : deux états.
