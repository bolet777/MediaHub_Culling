# Vérification — slice 057

Slice close avec réserves le 2026-12-14. Cyril a donné sa validation manuelle et autorisé le commit (T005). Le détail des gestes du `quickstart.md` n'a pas été rapporté.

## Tests automatisés (lancés 2026-12-14)

**`ContentSearchStatusLineLayoutTests`** (ligne d'état recherche par contenu) :

| Test | Couvre |
|------|--------|
| `testV04720`–`22` | Hauteurs, fenêtre 720 pt, repères |
| `testV057_StatusActionsAvoidPopupButton` | Branche large vs étroite, pas de `NSPopUpButton` |
| `testV057_StatusActionsSwitchToCompactWhenActionsGrow` | À 360 pt fixes, passage inline → compact quand l'offre « Actualiser » s'ajoute |
| `testV057_CompactOverflowMenuActionsReachModel` | Même exécutant que le menu après « Détails ▾ » : « Détails » et « Actualiser » |

**`HeaderCompactLayoutTests`** (en-tête compact 056, non régressé) : exécuté avec le même filtre. Bilan rapporté : **11 tests ciblés, 0 échec** pour les deux classes. La suite complète n'a pas été relancée.

Ce qui n'est pas couvert par les tests : fluidité au défilement ; clic XCTest sur le popover SwiftUI « Détails ▾ » (l’exécutant des actions est couvert).

## Mesures acquises (vraie fenêtre, Release)

Bibliothèque « Librairie », 81 102 photos. Fenêtre 1 445 × 752 pt, vignettes 208 × 192. Exploration terminée, mots-clés et index sémantique au repos. Résultat « coiffeur » stable : 200 photos, correspondance nette (`strength=clear`), pas d'atténuation, « Afficher 200 de plus » affiché. « Nom » : 8 hauteurs de vue (4 832 pt, vue haute de 604 pt). « Contenu » : document entier (7 738 pt, vue haute de 516 pt à cause du pied). Cadence 120 Hz, avance d'environ 1 600 pt/s. `over32` compte les écarts entre images supérieurs à 32 ms. `flush` est le temps passé dans le flush d'affichage.

Avant (menu compact encore mesuré à chaque disposition) :

| Passage | over32 | p95 | max | flush max |
|---------|-------:|----:|----:|----------:|
| Nom, 2e descente | 0 | 9 ms | 26 ms | 9 ms |
| Nom, 2e remontée | 0 | 17 ms | 25 ms | 11 ms |
| Contenu, 2e descente | 27 | 33 ms | 50 ms | 36 ms |
| Contenu, 2e remontée | 27 | 33 ms | 43 ms | 34 ms |

Les 27 écarts suivent les rangées, dans les deux sens, au second passage (vignettes déjà en mémoire, aucune mise à jour de la grille, indexation au repos).

Après (une seule branche d'actions, sans `ViewThatFits` ni menu AppKit) :

| Passage | over32 | p95 | max | flush max |
|---------|-------:|----:|----:|----------:|
| Nom, 2e descente | 0 | 9 ms | 25 ms | 10 ms |
| Nom, 2e remontée | 0 | 17 ms | 26 ms | 11 ms |
| Contenu, 1re descente | 0 | 17 ms | 26 ms | 14 ms |
| Contenu, 1re remontée | 0 | 17 ms | 26 ms | 12 ms |
| Contenu, 2e descente | 0 | 17 ms | 26 ms | 17 ms |
| Contenu, 2e remontée | 0 | 24 ms | 26 ms | 12 ms |

Le mode « Nom » ne régresse pas. Le résultat affiché après correction montre toujours « Analyser » et « Détails » en ligne, et « Afficher 200 de plus ».

Ces mesures ont été obtenues avec le banc expérimental `ScrollFluidityBench`, avant son retrait et celui des sondes associées. Elles décrivent la version instrumentée ; aucune nouvelle mesure n'a été effectuée sur la version finale.

## Réserves à la clôture

- Le défilement sur une correspondance faible atténuée (opacité 0,55) n'a pas été mesuré ; la requête essayée restait une correspondance nette.
- Le clic réel sur « Détails ▾ » n'est pas confirmé séparément dans le retour manuel.