# Recherche — fluidité du défilement après « Contenu » (slice 057)

**Date** : 2026-12-14

Mesure avant toute correction du mécanisme, build Release, vraie fenêtre, bibliothèque « Librairie » (81 102 photos). Fenêtre 1 445 × 752 pt, vignettes 208 × 192 pt. Exploration, indexation des mots-clés et index sémantique au repos. Le résultat « coiffeur » est stabilisé : 200 photos, correspondance nette, pas d'atténuation, « Afficher 200 de plus » présent. Le mode « Nom » parcourt 8 hauteurs de vue (4 832 pt) ; « Contenu » parcourt tout le document (7 738 pt). Plusieurs allers-retours. Le premier passage décode encore des vignettes ; les suivants non.

## Décision : le défilement d'un résultat stabilisé relançait la mesure de toute la fenêtre

**Choix** : ne plus mesurer, à chaque disposition, les deux présentations des actions d'état. Monter une seule branche : les boutons en ligne quand ils tiennent, sinon le bouton « Détails ▾ » et son menu local.

**Motif** : sur un résultat stabilisé, chaque nouvelle rangée de vignettes invalidait la fenêtre. Le cycle d'affichage rappelait alors `NSHostingView.layout()` → `minSize()` → la mesure SwiftUI de toute la fenêtre. Dans cette mesure, `ViewThatFits` construisait le menu compact (`menuStyle(.borderlessButton)`, bouton surgissant AppKit) même quand la rangée large était celle affichée. Ce bouton se réinvalidait en boucle (environ 86 000 `needsLayout` sur un aller-retour). Le fil principal s'arrêtait environ 35 ms, une fois par rangée, à la descente comme à la remontée, y compris quand les vignettes étaient déjà en mémoire et qu'aucune mise à jour SwiftUI de la grille n'avait lieu.

Le même parcours en mode « Nom », qui n'a pas cette ligne d'état, restait sous une douzaine de millisecondes dans le flush, sans image au-delà de 32 ms sur les passages réchauffés.

**Écarté** :

- Réduire le nombre de résultats, masquer l'atténuation, le pied « Afficher 200 de plus », les filtres ou l'ancrage de largeur (055). Le pied masqué et l'atténuation (inactive sur ce résultat net) ne changeaient pas l'à-coup.
- Vider `needsLayout` sur la fenêtre, ou empêcher la grille de remonter sa taille intrinsèque. L'à-coup restait dans le flush : la boucle recommençait pendant le cycle d'affichage.
- Remplacer le menu par un bouton tout en le laissant dans la seconde branche de `ViewThatFits`. L'à-coup restait : c'est la mesure des deux branches qui relance la fenêtre, pas seulement la classe du contrôle.
- Attribuer l'à-coup au décodage, au verrou du cache disque, au volume des bitmaps ou à l'espace colorimétrique. Passages réchauffés : aucun chargement, attente de verrou nulle, et un filtre « Nom » de 423 photos avec le même volume d'images restait fluide.

## Décision : ce que la mesure ne couvre pas

Le cas atténué (correspondance faible, opacité 0,55) n'a pas été produit : une requête sans rapport restait une correspondance nette. Le bandeau faible a son propre `ViewThatFits`, sans menu. La ligne d'actions corrigée est la même dès qu'elle est affichée.

La latence de la recherche et le classement en cours sont hors sujet : la mesure attend un résultat stable, explication absente, indexation au repos.
