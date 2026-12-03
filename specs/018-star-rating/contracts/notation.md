# Contrat: Notation par étoiles

Contrat d'interface de `specs/018-star-rating`. Les phrases entre guillemets sont exactes.

## 1. Place

Dans le bloc « Votre décision », de haut en bas :

1. Le titre et la ligne de décision, inchangés.
2. Les trois boutons Conserver, À revoir, Rejeter, inchangés.
3. La rangée de note.
4. « Sans décision », inchangé.
5. La case « Passer à la photo suivante après une décision », inchangée dans son libellé et son effet.

La rangée reste dans la colonne de droite à 1 020 × 640. Elle ne change pas la taille minimale de la fenêtre ni les trois colonnes.

Avec deux photos ou plus, le panneau de groupe montre la même rangée sous les trois boutons. L'état de décision du groupe et l'état de note du groupe sont deux textes.

## 2. Rangée

Identifiant du groupe : `decision-rating-slot`.

| Commande | Identifiant | Geste | Accessibilité |
|---|---|---|---|
| Étoile de rang n, n de 1 à 5 | `decision-rating-star-n` | pose n | « Noter 1 étoile » ou « Noter n étoiles » |
| Sans note | `decision-rating-clear` | efface | « Sans note, raccourci 0 » |

Les boutons ne prennent pas le focus. Après le clic, le clavier revient à la vue qui trie.

Présentation :

- Les étoiles 1 à n sont pleines, teinte cuivre déjà utilisée. Les autres sont vides. Le vert n'est pas utilisé.
- Sous les étoiles, une ligne d'état dit « Sans note », « 1 étoile », ou « n étoiles » pour n de 2 à 5.
- Quand l'état uniforme est l'absence de note, cette ligne est le bouton « Sans note » : un seul libellé, marqué comme choix.
- Quand une note est affichée, la ligne d'état dit le nombre et le bouton « Sans note » est la ligne suivante, non marqué. Il efface.
- L'étoile dont le rang est exactement la note est marquée comme choix. Les étoiles pleines de rang inférieur ne le sont pas : le remplissage montre le niveau, le choix montre la valeur.
- Le texte et la marque suffisent sans la couleur.
- Valeur annoncée du groupe : « Sans note » ou « n étoiles sur 5 ».
- Aide : « Note personnelle de 1 à 5. Elle ne change pas la décision et n'écrit rien dans le fichier. Raccourcis 1 à 5, 0 pour Sans note. »

Sans photo sélectionnée, les commandes sont inactives.

Redemander la note déjà enregistrée, ou effacer quand il n'y a pas de note, ne change pas le texte et ne réécrit pas.

## 3. Groupe

Cible : les photos sélectionnées au moment du geste, dans l'ordre de la grille, sans la vue agrandie et sans la comparaison. Dans ces deux vues, la cible est la photo affichée ou le volet actif.

| État | Rangée | Texte |
|---|---|---|
| Une seule note, ou toutes sans note | comme une photo | « Sans note », « 1 étoile » ou « n étoiles » |
| Mélange | aucune étoile choisie, « Sans note » non choisi, cinq étoiles vides | « Notes variées : 5 étoiles : 2 · 1 étoile : 1 · sans note : 4 » |

La phrase de mélange n'inclut que les comptes non nuls, de 5 vers 1, puis « sans note ». Elle est aussi la valeur accessible.

Poser n note chaque photo encore présente. Effacer retire la note de chacune. La sélection reste.

## 4. Touches

| Caractère produit | Effet |
|---|---|
| `1` `2` `3` `4` `5` | pose cette note sur la cible |
| `0` | efface la note de la cible |

La garde est celle de P, R, X et U : vue qui porte le clavier, fenêtre principale active, une photo sélectionnée, pas une répétition, pas de Commande, pas d'Option, pas de Contrôle, pas une feuille, pas un panneau modal. Maj seule ne bloque pas. Un champ de saisie reçoit le chiffre.

`6` `7` `8` `9` et les autres caractères ne sont pas des raccourcis de note. P, R, X, U, les flèches, Espace, Échap, Z, C et Tab gardent leur effet.

Le rappel en bas de fenêtre ajoute « 1–5 noter » et « 0 sans note », et sa phrase accessible le dit. Il n'ajoute ni filtre ni compteur.

## 5. Avance

Une note ne change pas la photo sélectionnée, même si la case d'avance est cochée. L'aide de la case ajoute : « Une note ne fait pas passer à la photo suivante. »

Après une note, Conserver, À revoir et Rejeter avancent encore selon la règle actuelle. « Sans décision » n'avance pas. La comparaison et un groupe de deux photos ou plus continuent de ne pas avancer après une décision.

## 6. Messages

Non modaux. Ils ne prennent pas le focus.

| Situation | Texte |
|---|---|
| Une photo, enregistrement impossible | « La note n'a pas été enregistrée. La photo garde sa note précédente. » |
| Une photo absente | « Cette photo n'est plus dans la bibliothèque. Aucune note n'a été enregistrée. » |
| Groupe noté n, toutes changées | « 12 photos notées 3 étoiles. » |
| Groupe, certaines déjà à n | « 6 photos notées 3 étoiles. 2 l'étaient déjà. » |
| Groupe, une absente | « 5 photos notées 3 étoiles. 1 n'existe plus. » |
| Groupe effacé | « Notes retirées pour 4 photos. » |
| Groupe, certaines déjà sans note | « Notes retirées pour 4 photos. 2 étaient déjà sans note. » |
| Groupe, rien à changer | « Aucune photo n'a changé de note. » |
| Groupe, erreur | « La note n'a pas été enregistrée. Aucune des 12 photos n'a été modifiée. » |
| Annulation | « Notes précédentes rétablies pour 8 photos. » |
| Annulation, une absente | « Notes précédentes rétablies pour 7 photos. 1 n'existe plus. » |

Les nombres des exemples suivent le geste réel. « 1 photo » au singulier quand une seule a changé. « 1 étoile » quand la note posée est 1, sinon « n étoiles ».

Le bouton « Annuler » n'apparaît que si le geste de groupe a changé au moins une note. Il disparaît si une note ou une décision est enregistrée ensuite, si le message est fermé, ou si la bibliothèque change. L'annulation ne modifie alors rien. Une note d'une seule photo n'affiche pas ce bouton.

## 7. Ce que ce contrat n'affiche pas

Pas d'étoile sous les vignettes. Pas de filtre. Pas de compteur d'étoiles. Pas de collection « cinq étoiles ». Pas de ligne « note du fichier ». Pas de seconde case d'avance. Pas de demi-étoile. La pastille de décision reste seule sur la vignette.
