# Requirements Checklist: Tri et modes d'affichage

**Purpose**: Vérifier que la spécification dit assez clairement le tri, la liste, la mémoire, l'accessibilité et les limites, avant l'implémentation.
**Created**: 2026-12-06
**Feature**: [spec.md](../spec.md)

**Note**: Liste de qualité des exigences, produite pour la relecture. Elle ne vérifie pas le code.
**Review Ownership**: Cette liste appartient au relecteur. Cocher un item signifie que l'exigence est jugée assez claire, pas que le logiciel est fait.
**Marker Semantics**: `[x]` veut dire que le critère de qualité est satisfait. Cela ne veut pas dire qu'une tâche est terminée.

## Requirement Completeness

- [x] CHK001 Les deux commandes, leur place à droite de « Filtres » et les entrées exactes de chaque menu sont-elles nommées ? [Completeness, Spec §FR-001, Spec §FR-002]
- [x] CHK002 Le contenu minimal d'une ligne de liste est-il énuméré, y compris ce qui n'est pas une colonne ? [Completeness, Spec §FR-009]
- [x] CHK003 Les gestes repris depuis la grille sont-ils listés un par un, y compris le refus de dépôt sur une collection intelligente ? [Completeness, Spec §FR-010]
- [x] CHK004 La portée de la préférence, son moment d'écriture et le cas absent ou illisible sont-ils tous les trois écrits ? [Completeness, Spec §FR-014]
- [x] CHK005 Le sort d'un brouillon de filtres ouvert en même temps qu'un menu de présentation est-il spécifié ? [Completeness, Spec §FR-005]

## Requirement Clarity

- [x] CHK006 La comparaison des chemins est-elle décrite en deux temps vérifiables, avec des exemples de casse, d'accent et de dossiers ? [Clarity, Spec §FR-007, Spec §Edge Cases]
- [x] CHK007 « Inverse exact » est-il distingué d'un autre critère de tri ? [Clarity, Spec §FR-006]
- [x] CHK008 « Compact » pour une ligne est-il rendu observable, par rapport à une cellule de grille et à la fenêtre minimale ? [Clarity, Spec §FR-009]
- [x] CHK009 La photo principale est-elle définie par le comportement déjà connu du panneau et de la vue agrandie ? [Clarity, Spec §Key Entities]
- [x] CHK010 L'état visuel actif des boutons est-il limité au menu ouvert, et l'icône de « Affichage » est-elle distinguée de celle de « Trier » ? [Clarity, Spec §FR-001, Spec §FR-003]

## Requirement Consistency

- [x] CHK011 Le même ordre sert-il la grille, la liste, les flèches, la plage, ⌘A, les actions groupées, la vue agrandie et la comparaison ? [Consistency, Spec §FR-008, Spec §FR-013]
- [x] CHK012 La conservation de la sélection est-elle la même pour un changement de sens et un changement de mode ? [Consistency, Spec §FR-012, User Story 1, User Story 2]
- [x] CHK013 Le mode vignettes au sens croissant est-il décrit comme le comportement déjà livré, dans les exigences et dans les critères de succès ? [Consistency, Spec §FR-018, Spec §SC-007]
- [x] CHK014 Les maquettes citées séparent-elles le placement des boutons et la palette, sans ajouter d'autre fonction ? [Consistency, Spec §Input, Spec §Assumptions]

## Acceptance Criteria Quality

- [x] CHK015 Chaque critère de succès se vérifie-t-il par un résultat observable, sans nommer un mécanisme interne ? [Measurability, Spec §SC-001 à SC-007]
- [x] CHK016 Le critère sur une grande bibliothèque donne-t-il un seuil et l'absence d'attente du décodage de chaque photo ? [Measurability, Spec §SC-004]
- [x] CHK017 Le critère de mémoire après relance couvre-t-il une autre bibliothèque et le cas où rien n'a encore été choisi ? [Acceptance Criteria, Spec §SC-003]

## Scenario Coverage

- [x] CHK018 Les scénarios couvrent-ils la recherche et les filtres actifs dans chaque périmètre nommé ? [Coverage, User Story 1]
- [x] CHK019 Les scénarios de liste couvrent-ils la sélection multiple, ⌘A, la plage, la vue agrandie, les étoiles, la décision et le glisser-déposer ? [Coverage, User Story 2]
- [x] CHK020 Le parcours au clavier seul et l'annonce VoiceOver ont-ils chacun un scénario ? [Coverage, User Story 3, Spec §FR-017]
- [x] CHK021 Le résultat vide et la fenêtre la plus petite ont-ils un scénario, distinct du parcours principal ? [Coverage, User Story 3]

## Edge Case Coverage

- [x] CHK022 Les chemins qui ne diffèrent que par la casse ASCII, les accents et le même nom dans deux dossiers sont-ils des cas limites ? [Edge Case, Spec §Edge Cases]
- [x] CHK023 Choisir à nouveau le choix déjà actif, une sélection vide, et une sélection hors écran sont-ils spécifiés ? [Edge Case, Spec §FR-004, Spec §FR-012]
- [x] CHK024 Une découverte encore en cours et une photo illisible ou indisponible ont-elles une place dans l'ordre ? [Edge Case, Spec §Edge Cases]
- [x] CHK025 ⌘A sur un résultat vide et sur un grand résultat est-il borné au résultat entier, pas aux lignes visibles ? [Edge Case, Spec §Edge Cases]

## Non-Functional Requirements

- [x] CHK026 L'absence de nouvelle découverte, la réutilisation du cache de vignettes et l'annulation lorsqu'une ligne quitte l'écran sont-elles exigées ? [Non-Functional, Spec §FR-015]
- [x] CHK027 Les exigences d'accessibilité disent-elles ce qui est annoncé, et que la couleur ne porte pas seule l'information ? [Non-Functional, Spec §FR-017, Spec §SC-006]
- [x] CHK028 Le comportement dans la plus petite fenêtre déjà admise est-il exigé pour les boutons et pour une ligne ? [Non-Functional, Spec §FR-016, Spec §SC-005]

## Dependencies & Assumptions

- [x] CHK029 Le lien avec l'en-tête compact, et ce que cette slice ne rouvre pas, est-il écrit ? [Dependency, Spec §Lien]
- [x] CHK030 L'hypothèse sur la portée des préférences, l'absence de raccourci nouveau et les données d'essai est-elle séparée des exigences ? [Assumption, Spec §Assumptions]

## Ambiguities & Conflicts

- [x] CHK031 Le périmètre exclu — autre critère de tri, colonnes personnalisables, regroupement, tri par en-tête — est-il au même endroit que les exigences positives, sans les contredire ? [Consistency, Spec §Périmètre, Spec §FR-006, Spec §FR-009]
- [x] CHK032 Reste-t-il un marqueur de question ouverte dans la spécification ? [Ambiguity, Spec §spec.md]

## Notes

- Relues le 2026-12-06 avant implémentation. Chaque case atteste que l'exigence est assez claire. Elle n'atteste pas qu'un essai a été exécuté.
- Les questions de cadrage n'ont pas été reposées : le sens unique, les deux modes, les gestes repris, les exclusions et les vérifications étaient déjà dans la demande.
- Cocher ici ne coche pas `tasks.md`.
- `/speckit-implement` peut lire cette liste. Il ne doit pas cocher les items à la place du relecteur.
