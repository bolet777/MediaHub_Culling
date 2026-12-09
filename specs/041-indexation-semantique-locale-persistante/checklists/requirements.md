# Checklist : Exigences specification-quality

**Purpose** : Valider la complétude de [spec.md](../spec.md) avant implémentation.

## Content Quality

- [x] Pas de détail d’implémentation (langage mentionné seulement en plan/research)
- [x] Focus utilisateur / intégrité données et comportement observable
- [x] Rédaction pour parties prenantes non développeuses (scénarios US)
- [x] Toutes les sections obligatoires remplies

## Requirement Completeness

- [x] Aucun [NEEDS CLARIFICATION] restant dans le corps ; BQ-1/BQ-2 isolées
- [x] Exigences testables (FR-001–FR-014)
- [x] Critères de succès mesurables
- [x] Scénarios d’acceptation par user story
- [x] Cas limites : crash, corruption, identité catalogue, couples, réseau
- [x] Périmètre explicite (recherche UX hors scope)
- [x] Dépendances et hypothèses documentées

## Feature Readiness

- [x] Chaque US a des tests indépendants décrits
- [x] Alignement constitution traité (amendement proposé, non silencieux)
- [x] Aucune contradiction avec slice 039
- [x] Distinction budgets / mesures POC / reste à faire

## Notes

- BQ-1 clos : [adaptations.md](../adaptations.md).
- BQ-2 : migration `v20-catalog-instance-id` livrée (T003).