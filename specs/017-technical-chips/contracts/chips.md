# Contrat d'affichage : chips techniques

**Date** : 2026-12-03. S'applique au panneau de la photo affichée et au résumé déjà montré dans la comparaison. Ne s'applique pas à la grille.

## Premier niveau, lecture réussie et actuelle

Quatre lignes, dans cet ordre, espacement compact déjà utilisé (6 pt) :

| Ordre | Icône actuelle | Nom | Badge |
|---|---|---|---|
| 1 | `scope` | Netteté | `SharpnessChip.badge` |
| 2 | `sun.min` | Luminosité | `LuminanceChip.badge` |
| 3 | `circle.lefthalf.filled` | Tons sombres | `ToneQuantity.badge` de la part sombre |
| 4 | `circle.righthalf.filled` | Tons clairs | `ToneQuantity.badge` de la part claire |

Puis une ligne, texte secondaire, taille 12 : « Description des mesures, pas un verdict. »

Chaque ligne est un élément d'accessibilité combiné : « Netteté : Non évaluée », et de même pour les trois autres. L'icône est masquée à l'accessibilité. La couleur ne porte pas le sens.

### Dessin

- Icône 12 pt, teinte `Theme.copper`, largeur réservée 16 pt.
- Nom 12 pt, `Theme.textSecondary`, une ligne, tronqué en queue si besoin.
- Badge : capsule, texte 12 pt semibold `Theme.textPrimary`, fond `Theme.copper` à faible opacité (voisin de 0,16), marge horizontale voisine de 6 pt. Le même dessin pour les quatre badges.
- Pas de jauge, pas d'étoile, pas de pastille verte ou rouge, pas de `Color.green`, pas de `Color.red`, pas de teinte qui dépende du badge.
- Carte, titre « Indicateurs techniques », disclosure « Détails du calcul » en `Theme.copper` : inchangés.
- Alerte, lecture périmée, message d'état qui demande l'attention : `Theme.peach`, comme aujourd'hui. Ce ne sont pas des badges.

La ligne la plus longue à faire tenir dans les 280 pt utiles de la colonne (340 pt moins les marges déjà comptées dans le test de disposition) est le couple « Luminosité » + « Plutôt sombre », « Tons sombres » + « Modérés » ou « Nombreux », ou « Netteté » + « Non évaluée ». Si l'une dépasse, raccourcir le dessin du badge (marge, taille) sans changer le mot, sans élargir la colonne et sans abaisser la largeur minimale de la fenêtre. Le test de disposition mesure ces trois couples, dans le panneau, puis avec la comparaison ouverte et avec la vue agrandie.

## Résumé de comparaison

`summary`, pour une lecture qui montre des chips :

- variance utilisable : « Netteté : Non évaluée »
- variance absente ou inutilisable : « Netteté : Indisponible »

Pour un autre état : le message d'état, comme aujourd'hui. `PhotoComparison` continue d'afficher `summary` tel quel. Il n'y recolle pas la variance.

L'avertissement « Conditions de calcul différentes : ces indicateurs ne se comparent pas. » reste produit à part. Des badges identiques ne le suppriment pas.

## Détail

Ouvert sur demande. Textes sélectionnables, 11 pt, secondaire. Ordre :

1. Quand la variance est utilisable : « Indice technique disponible ; qualification de netteté non disponible dans cette version ». Cette phrase est absente sinon.
2. « Variance : » suivi de la forme compacte actuelle, ou « Variance : indisponible ».
3. La légende de netteté déjà livrée.
4. « La luminance moyenne décrit le niveau des codes. »
5. « Luminance moyenne : » suivi de la forme actuelle entre 0 et 1.
6. La légende de luminance déjà livrée, qui dit que ce n'est pas une preuve de bonne exposition.
7. « La part compte les pixels de cette zone de codes. Les seuils 29 et 225 ne sont pas les extrêmes 0 et 255. »
8. « Tons sombres : » suivi du pourcentage actuel.
9. La légende des tons sombres déjà livrée (seuil 29).
10. « Tons clairs : » suivi du pourcentage actuel.
11. La légende des tons clairs déjà livrée (seuil 225).
12. Taille analysée, orientation, formule, paramètres : textes déjà livrés.
13. « Affichage chips-v1. »
14. Les phrases HEIC ou de rendu d'analyse déjà ajoutées selon l'identifiant de paramètres.
15. La phrase déjà livrée « Variance du laplacien et proportions de tons. Ce n'est pas une décision. »

Les formes numériques sont celles de `TechnicalCopy.compact`, `TechnicalCopy.luminanceValue` et `TechnicalCopy.percent`. Cette slice ne les réécrit pas.

## États sans chips

Inchangés dans leur texte : absence, attente, périmé, échec, limites (`deepColor`, `undetermined`, `analysisBitmap`, `hdrRange`, `multipleImages`, `systemBranch`, et le message générique avec son détail). `rows` vide. `details` vide. Pas de ligne « Description des mesures, pas un verdict. »

## Hors de ce contrat

Notes ou étoiles sous les vignettes. Ligne Doublons. Série, meilleur cliché, similarité. Export. Réglage des seuils par la personne. Couleur de badge selon le mot.
