# Specification Quality Checklist: Séparer transaction fichier et codec JPEG/XMP

**Created**: 2026-12-15

**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] Aucun détail d'implémentation non requis
- [x] Centrée sur le comportement observable et l'intégrité des originaux
- [x] Sections obligatoires complètes

## Requirement Completeness

- [x] Aucun marqueur `[NEEDS CLARIFICATION]`
- [x] Exigences testables
- [x] Critères mesurables (inventaire public, tailles, références croisées, mutation)
- [x] Cas limites identifiés
- [x] Périmètre borné (aucun format, champ ni sidecar en plus)
- [x] Hypothèses identifiées

## Feature Readiness

- [x] Chaque exigence a un critère d'acceptation
- [x] Garanties du principe III reprises (sauvegarde hors dossier, temporaire voisin, double contrôle externe, restauration prudente)
- [x] Contrôles B et C de 062 couverts (FR-009)

## Notes

- B existe déjà en test automatisé ; seul C est ajouté (research §3).
