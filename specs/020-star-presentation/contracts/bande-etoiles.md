# Contrat — bouton et bande

La note et le filtre restent ceux de `specs/019-star-filter/contracts/filtre-notes.md`. Ce contrat ne décrit que ce qui se voit.

## Bouton

- Place : haut de la grille, immédiatement après « Mots-clés ».
- Fermé, sans filtre : « Étoiles ».
- Fermé, avec filtre : le nom du choix, pas seulement une couleur. Exemples : « Sans note », « Au moins 3 étoiles », « À vérifier ».
- Ouvert : les sept choix, dans l'ordre de la section « NOTES », avec les mêmes nombres.
- Choisir applique ce filtre et ferme la liste des mots-clés.
- Retrait : seulement « Retirer le filtre », déjà dans la barre. Il reste dans la fenêtre à 1 020 × 640.
- Aucun raccourci. Aucune collection.

## Bande

| Note affichée | Bande |
|---|---|
| 1 à 5 | ce nombre d'étoiles pleines pêche, le reste en contour cuivre |
| Sans note | cinq contours cuivre |
| À vérifier | le texte « À vérifier », aucune étoile, aucun chiffre |

- La bande est sous l'image. La coche de groupe et la marque d'état restent sur l'image.
- **Amendement de présentation du 2026-12-04** : l'icône de décision (coche, horloge ou croix, cadre carré fixe de 18 pt, symbole non déformé, teinte de la décision) n'est plus sur la photo. Elle est dans la bande, sur la même ligne, à droite, alignée sur le bord droit de la photo et centrée verticalement ; les cinq étoiles (ou « À vérifier ») sont centrées dans la moitié gauche. Sans décision, l'emplacement reste vide. Hauteur de la bande inchangée (18 pt). Comportements, raccourcis et sélection inchangés.
- Cliquer la bande sélectionne comme cliquer la photo. Cela ne note pas.
- Noter, effacer ou reprendre la note du fichier met à jour la bande de cette photo. Les autres vignettes ne se rechargent pas. Le défilement ne saute pas.
- Pas de score. Pas de « Meilleur choix ».

## Hors contrat

Vue agrandie, comparaison, écriture de fichier, sandbox, nouvelle règle de note.
