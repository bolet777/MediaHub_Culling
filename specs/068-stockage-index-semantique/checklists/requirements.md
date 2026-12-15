# Specification Quality Checklist: Séparer le stockage interne de `SemanticIndex`

**Created**: 2026-12-15

**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] Aucun détail d'implémentation non requis
- [x] Centrée sur le comportement observable et la maintenabilité auditée
- [x] Sections obligatoires complètes

## Requirement Completeness

- [x] Aucun marqueur `[NEEDS CLARIFICATION]`
- [x] Exigences testables
- [x] Critères mesurables (inventaire public, tailles, test déterministe, 30 exécutions)
- [x] Cas limites identifiés
- [x] Périmètre borné (schéma, format, pagination, reprises inchangés)
- [x] Hypothèses identifiées

## Feature Readiness

- [x] Chaque exigence a un critère d'acceptation
- [x] Les garanties de l'audit sont couvertes : fermeture unique, handles, admission exclusive (FR-008), atomicité du commit (FR-006), classification (FR-007), récupération après crash (suites existantes)

## Notes

- FR-008 ajoute une correction de concurrence à un refactor : justifiée (cause dans le cycle de vie isolé, échec observé en 065), testée de façon déterministe.
