# Specification Quality Checklist: Gestion des mots-clés depuis l’inspecteur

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

- Validation du 2026-12-07, première passe : les cinq histoires couvrent la consultation, l’ajout, la création, la persistance sans écriture de fichier, et l’accessibilité. FR-001 à FR-019 ont un scénario ou un cas limite correspondant. SC-001 à SC-009 se vérifient sans nommer de mécanisme de stockage.
- Révision du même jour : US6 et US7, FR-020 à FR-025, ajoutent l’accord propre et l’écriture dans les fichiers. `dc:subject` est le champ demandé par la personne, comme `xmp:Rating` l’était pour les notes. Le plan constate que la constitution 2.9.0 l’interdit encore. Cette liste ne coche pas une implémentation.
- La portée du vocabulaire est tranchée dans les Assumptions : la bibliothèque affichée, parce que les mots-clés existants sont déjà rangés et filtrés par bibliothèque.
- L’articulation fichier / association locale est décrite comme deux faits visibles (FR-004, FR-016, FR-017). Le moyen de les conserver est réservé au plan.
- Écart assumé avec la slice 035 : la section Mots-clés d’une sélection multiple décrit toute la sélection. Il est écrit dans l’histoire 1 et dans les Assumptions, pas laissé implicite.
