# Contrat : repères de décision

Grille et liste. Les titres et la légende de `Maquette/decision.png` ne sont pas des libellés.

## Emplacement

Sous l’image, sur la ligne des étoiles, bord droit de la photo en grille et bord droit de la ligne en liste. Le nom reste entre l’image et cette ligne en grille. La petite icône reste sous la photo. Un rejet ajoute en plus le grand X décrit plus bas, seulement sur la vignette.

## Formes et teintes

| Décision | Symbole | Glyphe | Fond | Visible |
|---|---|---|---|---|
| Conserver | `checkmark` | `#8FAE93` | `#4A4E45` | oui |
| À revoir | `clock` | `#C8825F` | `#513C33` | oui |
| Rejeter | `xmark` | `#E09A88` | `#4A342F` | oui |
| Sans décision | — | — | — | non |

Le glyphe est de la couleur du glyphe, centré dans un disque de 16 pt. Le disque n’est pas un aplat saturé à symbole blanc. Rejeter n’utilise pas de corbeille.

La croix terracotta se détache de son disque plus que la coche sauge et plus que l’horloge cuivre (contraste d’environ 5:1, contre environ 3,1:1 pour l’ancienne paire `#C98478` / `#5A423D`). Le glyphe reste terracotta : plus rouge que vert et que bleu, distinct du cuivre de la sélection et de la pêche des étoiles. Le disque `#4A342F` reste teinté, distinct du fond de carte `#2F2826`. Conserver et à revoir ne changent pas.

La grille et la liste lisent la même table. Une fenêtre plus étroite ou plus large ne déforme pas le disque. La ligne d’état de l’inspecteur reprend ce glyphe. Les commandes restent le cuivre du thème. La barre active sous Rejeter reste `#D46A5C`.

## Grand X sur la vignette rejetée

Variante « Bronze incrusté » de [`Maquette/bronzeincruste.png`](../../../Maquette/bronzeincruste.png). Grille et liste, dès que la décision affichée est rejeter. Il ne dépend pas du chargement de l’image : le voile, lui, attend encore une photo présente et affichée.

Une seule silhouette. Les deux diagonales sont réunies avant la couleur : le croisement a la même opacité que le milieu d’un bras.

| Partie | Couleur | Opacité |
|---|---|---|
| Corps | `#5C4034` | `0.50` |
| Bord intérieur | vers `#2A1C16` | la même `0.50` |
| Liseré | vers `#E4D0C0` | la même `0.50` |

L’épaisseur est `max(4 pt, 26 % du petit côté)`. Les bras suivent les diagonales du rectangle réel, avec des bouts arrondis, presque jusqu’aux coins. Le rectangle arrondi de la vignette, rayon 10 pt, découpe ce qui dépasse. Le premier essai à `0.13` (dans la plage de départ 10 à 15 %) disparaissait sur une photo claire déjà voilée à `0.50`. Le corps est donc à `0.50`, bronze plus sombre, toujours une seule opacité. Le voile ne s’applique pas à ce X.

Ce n’est pas une gravure calculée sur la photo. C’est le dessin du X, refait quand la vignette change de taille, posé au-dessus de l’image. La liste à 32 pt et une grande cellule utilisent la même règle.

Ce n’est pas une vue. Il ne reçoit ni clic, ni glisser-déposer, ni annonce supplémentaire. La petite croix sous les étoiles reste. Le cadre cuivre est composé au-dessus du X, à pleine opacité. Les badges d’erreur, la coche de groupe et le badge de couple restent au-dessus du X.

`prepareForReuse` et tout passage à conserver, à revoir ou sans décision retirent le X avant la photo suivante. Une cellule réutilisée pour un nouveau rejet le retrouve.

Il n’est pas dessiné dans l’aperçu détaillé, la vue agrandie ni la comparaison. Il n’est pas écrit dans le fichier, l’image décodée ni le cache.

## Hors de ce contrat

L’aperçu détaillé, la vue agrandie et la comparaison ne gagnent ni ce disque, ni le grand X. Leur ligne de décision actuelle reste en texte secondaire.
