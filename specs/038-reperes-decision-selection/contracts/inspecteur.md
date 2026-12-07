# Contrat : inspecteur

## Commandes

Conserver, À revoir et Rejeter affichent leur symbole actuel (`checkmark`, `clock`, `xmark`) en bronze `#C8825F`.

| État | Ce qui le distingue |
|---|---|
| Repos | fond carte, contour discret, pas de soulignement, opacité pleine |
| Survol | léger fond clair en plus du repos, raccourci plus lisible |
| Actif | fond cuivre translucide, contour cuivre, soulignement. Le soulignement s’épaissit si le contraste augmente ou si la couleur ne doit pas porter l’information |
| Inactif | opacité réduite, action impossible |

Les trois commandes ne se distinguent pas entre elles par le vert, l’ambre ou le rouge. Le libellé et la forme le font. « Sans décision » reste le lien texte actuel.

Les mêmes règles valent pour les commandes du panneau de groupe.

## Ligne d’état

Le symbole et la teinte suivent [reperes.md](reperes.md) pour la décision de la photo affichée. Sans décision : pas de disque, texte d’absence, teinte tertiaire.

Cette ligne n’est pas une commande. Le visualiseur et la comparaison ne la recopient pas : ils gardent leur texte secondaire actuel.
