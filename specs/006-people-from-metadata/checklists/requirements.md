# Specification Quality Checklist: Personnes issues des métadonnées

**Purpose**: Validate specification completeness and quality before proceeding to implementation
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

- Validation faite le 2026-12-01 par relecture, pas par un outil. Aucun marqueur `[NEEDS CLARIFICATION]` : les choix faits à la place de l'utilisateur sont des défauts documentés dans `research.md`, section 12.
- La spec cite des formats XMP (régions de visage MWG et Microsoft, « personne représentée » de l'IPTC Extension) parce que ce sont **l'objet** de la demande, pas un détail d'implémentation ; les noms d'espaces de noms, de tables et de fonctions sont dans `plan.md`, `data-model.md` et `contracts/`.
- **Particularité de cette slice** : une hypothèse technique (lecture ImageIO des structures imbriquées) conditionne le périmètre embarqué. Elle n'est **pas** un marqueur de clarification : elle est traitée par un essai borné (T001 à T004) et trois issues prévues. Le seul point qui peut devenir une question à l'utilisateur est l'issue C de T004.
- La spec **ne présume pas** que les photos de l'utilisateur contiennent des noms ou zones ; SC-001 à SC-011 se mesurent sur fixtures synthétiques.
- SC-010 compte des gestes de l'interface : un critère d'usage, pas de performance. SC-011 est un critère d'honnêteté (aucune capacité sans fixture).
- Les mots « reconnaissance », « identification » apparaissent dans la spec **comme exclus** (FR-019) ; aucun texte d'interface ne doit les employer.
