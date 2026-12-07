# Specification Quality Checklist: Couples DNG+JPEG

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-12-07
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Notes

- Validation du 2026-12-07, après rédaction. Le constat technique (extensions, contrainte du catalogue, lecteur d’images) est dans [diagnostic.md](../diagnostic.md), pas dans la spécification.
- La tension entre « le couple cible les deux membres » et « un filtre ne doit pas faire toucher un membre exclu » est tranchée dans `## Clarifications`, session 2026-12-07 : l’entrée groupée n’est publiée que si les deux membres sont dans le résultat. Aucun marqueur `[NEEDS CLARIFICATION]` ne reste.
- « 2 secondes », le badge « DNG + JPG », les libellés de consultation et le bilan « JPEG écrit · DNG : dans Culling uniquement » sont des critères observables, sans nom de langage ni de composant.
- Les critères de succès parlent de fichiers, d’entrées, d’empreinte du DNG et de bilans. Ils ne citent pas de framework.
- Hors périmètre et hypothèses bornent les RAW propriétaires, l’écriture DNG, les sidecars, la navigation par date de prise de vue et les essais sur vrais DNG.
