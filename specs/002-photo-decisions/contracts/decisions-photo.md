# Contract: Décisions sur les photos

Contrat observable de la fenêtre pour cette slice. Pas d'interface réseau. Les
états de données sont ceux de [data-model.md](../data-model.md). Ce contrat
complète `specs/001-browse-library/contracts/parcours-bibliotheque.md` : il en
remplace seulement la phrase « Aucune commande [...] de décision n'est
présentée comme utilisable », devenue fausse pour les décisions (et pour elles
seules).

## Actions

| Action | Libellé | Raccourci | Symbole | Donnée écrite |
|---|---|---|---|---|
| Conserver | « Conserver » | `P` | coche | `Decision.value = keep` |
| À revoir | « À revoir » | `R` | horloge | `Decision.value = maybe` |
| Rejeter | « Rejeter » | `X` | croix (jamais une corbeille) | `Decision.value = reject` |
| Revenir à Sans décision | « Sans décision » | `U` | tiret ou cercle vide | ligne supprimée |

Les quatre actions sont des boutons sous le titre « Votre décision » de la zone
d'aperçu. Chaque bouton indique son raccourci. Le bouton de la décision active
est mis en évidence. « Sans décision » n'est actif que si la photo porte une
décision. Les boutons sont inactifs sans photo sélectionnée. Un rappel des
raccourcis (flèches, `P`, `R`, `X`, `U`) est visible en bas de la fenêtre.

Un clic sur un bouton rend le focus clavier à la grille : l'action suivante,
au clavier, agit immédiatement.

## États visibles

| État | Aperçu | Grille |
|---|---|---|
| Sans décision | texte « Sans décision », aucun bouton mis en évidence | aucun indicateur |
| Conserver | texte « Conservée », bouton Conserver en évidence | pastille avec coche |
| À revoir | texte « À revoir », bouton À revoir en évidence | pastille avec horloge |
| Rejeter | texte « Rejetée », bouton Rejeter en évidence | pastille avec croix |

« Sans décision » et « À revoir » ne partagent ni texte, ni symbole, ni mise en
évidence. La photo « Rejetée » reste dans la grille, au même emplacement, avec
son indicateur et sa vignette. Aucun état n'est lisible comme une suppression.

L'indicateur et le texte de l'aperçu ont un libellé d'accessibilité qui dit la
décision.

## Raccourcis : quand ils agissent

Un raccourci s'exécute **seulement** si toutes ces conditions sont vraies :

| Condition | Sinon |
|---|---|
| La grille est le premier répondeur de la fenêtre | rien (une zone de saisie reçoit la frappe) |
| La fenêtre est la fenêtre principale active de l'application active | rien |
| Aucun panneau système, feuille ou boîte de dialogue n'est ouvert | rien |
| Aucune touche ⌘, ⌃ ou ⌥ n'est enfoncée | rien (les raccourcis du système et des menus gardent leur sens) |
| La frappe n'est pas une répétition automatique | rien |
| Une photo est sélectionnée | rien |

Le caractère est lu sans tenir compte de la casse ni de la disposition du
clavier. Les flèches ne sont pas touchées : elles gardent le comportement de la
slice 001.

L'action s'applique à la photo sélectionnée **au moment de la frappe**.

## Passage à la photo suivante (User Story 4)

| Réglage | Conséquence après « Conserver », « À revoir » ou « Rejeter » | Après « Sans décision » |
|---|---|---|
| Désactivé (défaut) | la sélection reste | la sélection reste |
| Activé | la photo suivante de la grille est sélectionnée, une fois, **après l'enregistrement réussi**, y compris pour une décision déjà enregistrée à l'identique (rien n'est réécrit, le choix est confirmé) ; sur la dernière photo la décision est enregistrée et la sélection reste | la sélection reste |

La case « Passer à la photo suivante après une décision » est visible dans le
bloc « Votre décision ». Son état est mémorisé. Elle n'est jamais activée sans
le geste de l'utilisateur.

## Erreurs

| Cas | Ce que la personne voit |
|---|---|
| Écriture refusée par le catalogue | **bannière non modale** en bas de la fenêtre (texte lu par l'accessibilité, annoncée, fermable par une croix, effacée par la décision suivante enregistrée ou par un changement de bibliothèque) ; ni alerte ni feuille, les raccourcis et les flèches continuent d'agir ; l'état affiché reste celui du catalogue ; **la sélection n'avance pas**, même avec l'option activée |
| Photo disparue entre la sélection et l'action | aucune décision écrite ; la photo n'est plus sélectionnée |

## Ce que ce contrat n'autorise pas

Aucune action sur les fichiers, aucune écriture dans un dossier de photos,
aucun sidecar, aucune donnée écrite chez une autre application. Pas de filtre,
de compteur, d'étoile, de lot, ni de commande globale de menu.
