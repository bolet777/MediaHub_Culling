# Feature Specification: Clic sur une étoile fluide avec la fenêtre affichée

**Feature Branch**: `090-clic-etoile-fluide` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-18

**Status**: Close le 2026-12-18. Clic 29 ms (objectif atteint) ; plus long blocage 80 ms (objectif de 50 ms non atteint, remède de fond `@Observable` noté dans l'audit)

**Input**: décision de l'auteur du 2026-12-18, après le contrôle de la 089 (« l'étoile suit, mais avec un délai ») :
- Objectif : moins de 50 ms de blocage par dessin au clic, sur Librairie (81 102 photos), fenêtre affichée.
- Étape 1 : `displayedRatingKeys` et `noteFilterCounts` calculés une fois par changement de notes, et non à chaque dessin. Mesure.
- Étape 2, seulement si l'objectif n'est pas atteint :
  - `actionTargetPhotoIDs` gardé en mémoire ;
  - `PhotoGridView` sans parcours complet ;
  - pas de publication de `fileWriteInFlight` / `fileWriteLaunches` quand rien de visible ne change.
- Le passage à `@Observable` est hors slice : il est noté dans l'audit comme remède de fond.

## Cause mesurée (089, fenêtre affichée)

`AppModel` est un `ObservableObject`. Chaque `@Published` modifié fait redessiner toute la fenêtre. À chaque dessin, deux propriétés calculées parcourent toutes les photos de la bibliothèque et appliquent à chacune la règle de la note affichée :
- `displayedRatingKeys`, transmis à la grille : 44 ms à 81 102 photos ;
- `noteFilterCounts`, lu par la section du filtre par note : 44 ms.

Ensemble, elles représentent 47 % du temps de dessin. Un clic provoque plusieurs dessins.

## Exigences (étape 1)

- **FR-001** : `NoteDisplayIndex` garde, pour chaque photo, la note affichée, sa clé pour la grille et les décomptes du filtre par note. Ses résultats sont identiques à ceux du calcul complet : `displayedRatingKey` et `NoteFilterCounts.tally`.
- **FR-002** : `displayedRatingKeys` et `noteFilterCounts` lisent l'index. L'index est reconstruit une seule fois après un changement de `photos`, ou quand trop de notes changent ensemble. Un dessin sans changement ne recalcule rien.
- **FR-003** : Le clic (`showCommittedNote`) met à jour une seule photo dans l'index. Une relecture complète qui ne change que quelques photos ne met à jour que celles-là.
- **FR-004** : Aucun comportement visible ne change.

## Critères de réussite

- **SC-001** : `StarClickMeasureTests` avec `MEDIAHUB_MEASURE_STAR_WINDOW=1`, 81 102 photos : plus long blocage du fil principal par clic sous 50 ms (médiane), sinon étape 2.
- **SC-002** : Tests de l'index : égalité avec le calcul complet après reconstruction, après une mise à jour photo par photo et après une suite aléatoire de changements. Chaque test échoue sous le sabotage qui lui correspond.
- **SC-003** : `./Scripts/test.sh full` vert.
