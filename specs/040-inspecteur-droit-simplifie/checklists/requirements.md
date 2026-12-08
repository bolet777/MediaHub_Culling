# Specification Quality Checklist: Inspecteur droit simplifié

**Purpose**: Valider la complétude et la qualité de la spécification avant la planification
**Created**: 2026-12-07
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] Aucun détail d’implémentation imposé dans la spécification (les types Swift ne sont cités que comme références à l’existant)
- [x] Centrée sur la valeur pour la personne qui trie (réduction de hauteur, de répétition, de bruit ; gestes de tri immédiats)
- [x] Écrite pour des lecteurs non techniques dans les histoires ; les références de code sont dans les contrats
- [x] Toutes les sections obligatoires sont complétées

## Requirement Completeness

- [x] Aucun marqueur [NEEDS CLARIFICATION] ne reste
- [x] Les exigences sont testables et sans ambiguïté (FR-001 à FR-032)
- [x] Les critères de succès sont mesurables (SC-001 à SC-010) ; SC-001 dépend d’une mesure de référence prise avant changement (tâche T002)
- [x] Les critères de succès ne dépendent d’aucune technologie imposée
- [x] Tous les scénarios d’acceptation sont définis
- [x] Les cas limites sont identifiés
- [x] Le périmètre est borné (section « Hors périmètre »)
- [x] Les dépendances et hypothèses sont identifiées (slices 015, 035 à 039)

## Feature Readiness

- [x] Chaque exigence fonctionnelle a un critère d’acceptation ou une ligne du contrat de correspondance
- [x] Les histoires couvrent les parcours principaux (photo seule, couple, décision, note, sections, pied, états, essais)
- [x] La fonction « aucune commande ne disparaît » est vérifiable : [contracts/correspondance.md](../contracts/correspondance.md)
- [x] La spécification n’étend aucun format, ne modifie aucune métadonnée, n’ajoute aucune règle de synchronisation (FR-002)
- [x] Les écarts avec les documents et slices antérieurs sont signalés dans [plan.md](../plan.md), pas décidés en silence

## Notes

- Les choix par défaut pris sans question bloquante sont dans « Clarifications » de la spécification et sont à confirmer à la relecture : bouton d’agrandissement, « + » de Collections en sélection multiple, boutons de décision hors tabulation, menu d’en-tête absent sans action, nouveaux statuts de note, texte « Aucune action disponible », pied fixe.
- Un risque de présentation trompeuse (statut « Écrite dans le fichier ») est traité par FR-016 et SC-007.
