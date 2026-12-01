# Specification Quality Checklist: Mots-clés des photos et filtre par mot-clé

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-12-01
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

- Validation du 2026-12-01, première passe. Les trois récits couvrent voir les mots-clés d'une photo (avec la lecture et l'indexation qui la rendent possible), filtrer par un mot-clé, actualiser sans toucher aux décisions.
- **Écarts assumés avec « pas de détail d'implémentation »**, tous demandés par l'utilisateur : les **noms de champs** de métadonnées (`dc:subject`, `lr:hierarchicalSubject`, `digiKam:TagsList`, `MicrosoftPhoto:LastKeywordXMP`) et les extensions de fichier sont des *formats pris en charge*, c'est-à-dire un comportement observable (« définis les champs et formats réellement pris en charge »). `SC-010` cite la famille `src_` pour traduire « une seule famille de tables recalculable », comme `SC-009` de la slice 002. La spec ne cite ni langage, ni bibliothèque, ni API de lecture (ImageIO n'apparaît que dans les hypothèses vérifiées).
- Aucun marqueur de clarification. Les choix sans réponse de l'utilisateur sont dans Assumptions et tranchés dans `research.md` : règle du sidecar (en entier, non réglable), absorption d'un mot-clé plat par la seule dernière composante, filtre non conservé, actualisation par ⌘R, GIF et WebP non lus pour l'intégré.
- Aucune décision n'est réellement bloquante ; la limite d'identité (fichier vu absent puis recréé) est écrite en FR-026 et en Edge Cases, sans promesse.
- Les fixtures (matrice F01 à F22) vivent dans `plan.md`, pas dans la spec ; la spec fixe seulement les critères observables qui s'y mesurent (SC-001, SC-002, SC-003).
