# Checklist : qualité des exigences de l’inspecteur

**Purpose**: Contrôler que les exigences sont complètes, claires et cohérentes pour l’interface, l’accessibilité et le périmètre des actions. Ce n’est pas un test de l’implémentation.
**Created**: 2026-12-07
**Feature**: [spec.md](../spec.md)

## Complétude des commandes

- [x] CHK001 Chaque identifiant de `DecisionCommandID` a une ligne dans correspondance.md § 7 [Completeness, correspondance.md]
- [x] CHK002 Chaque identifiant `couple-*`, `technical-reading-*`, `group-*` a une destination ou est déclaré hors inspecteur (C-80, C-81) [Completeness]
- [x] CHK003 Les textes supprimés de l’affichage normal (ligne « Conservée », « présent », « Options », lettre de raccourci) ont un équivalent accessible nommé [Completeness, § 8]
- [x] CHK004 Chaque texte nouveau ou modifié est dans la table « Textes nouveaux ou modifiés » [Traceability, FR-003]

## Clarté et mesurabilité

- [x] CHK005 « Environ 184 pt » d’aperçu est lié à une règle de ratio et à une largeur de panneau (Assumptions) [Clarity, FR-007]
- [x] CHK006 « Nettement moins haut » est remplacé par une cible relative mesurée avant changement (SC-001, T002) [Measurability]
- [x] CHK007 « Boutons bas » a une hauteur minimale, une largeur minimale et un repli à taille de texte agrandie [Clarity, FR-011, SC-003]
- [x] CHK008 « Discrète » (commande Réglages) a une taille minimale de cible [Clarity, reglages.md]
- [x] CHK009 « Statut d’attention » est défini par une liste d’identifiants, pas par un adjectif [Clarity, note.md]

## Cohérence

- [x] CHK010 L’ordre des sections est le même dans spec, organisation.md, correspondance.md et tasks.md [Consistency]
- [x] CHK011 La liste focalisable est la même dans la Clarification Q3, accessibilite.md et reglages.md [Consistency]
- [x] CHK012 Le bilan par fichier d’un couple est décrit de la même façon dans US2, US4, FR-027, note.md et etats.md (E33) [Consistency]
- [x] CHK013 Le comportement de « Afficher séparément » (deux accès, une fonction) est identique dans spec, entete-apercu.md et correspondance.md [Consistency]

## États et cas limites

- [x] CHK014 Chaque état de la demande (photo seule, couple concordant et différent, sélection multiple, indisponible, illisible, lecture, erreur, conflit, écriture en attente, aucune sélection) est dans etats.md [Coverage]
- [x] CHK015 Le cas d’une écriture vérifiée sur un fichier modifié depuis est couvert par un statut, un détail, une action et un critère de succès [Coverage, SC-007]
- [x] CHK016 La cible des actions est dite indépendante du format consulté, avec un critère de succès (SC-006) [Clarity, FR-026]
- [x] CHK017 Les états de colonne vide et de fenêtre minimale sont définis (E01, E42) [Edge cases]

## Accessibilité et clavier

- [x] CHK018 Chaque icône sans texte a un libellé accessible nommé, dont les trois exigés par la demande [Completeness, FR-029]
- [x] CHK019 Échap et le retour du focus sont définis pour menu, popover et feuille [Clarity, accessibilite.md]
- [x] CHK020 Aucune cible interactive n’est définie sous 28 × 28 pt, ni sous sa taille actuelle (SC-008) [Measurability]
- [x] CHK021 Un risque de perte de clavier par la grille est nommé avec un repli [Risk, research.md § 11]

## Périmètre et sécurité des données

- [x] CHK022 Aucune exigence n’ajoute une écriture, un format, une règle de synchronisation ou une préférence (FR-002, data-model.md) [Scope]
- [x] CHK023 Aucun geste de consultation, de dépliage, ou d’ouverture de menu ou de feuille n’écrit (FR-030) avec un critère vérifiable (SC-006) [Safety]
- [x] CHK024 Les essais non faits (VoiceOver, vrais DNG, parcours réel) sont nommés « non vérifié » (SC-010) [Honesty]

## Notes

Cocher au fil de la relecture ; consigner les écarts trouvés dans `analysis.md` ou dans la spécification.

Relue le 2026-12-07 avec l'analyse de cohérence ([analysis.md](../analysis.md), 9 constats corrigés) puis à la fin de l'implémentation. Cocher ici dit que l'**exigence** est claire et complète ; ce que l'implémentation prouve, et ce qui reste non vérifié, est dans [verification.md](../verification.md).
