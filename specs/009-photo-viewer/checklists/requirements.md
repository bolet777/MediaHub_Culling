# Specification Quality Checklist: Examiner une photo en grand

**Purpose**: Validate specification completeness and quality before proceeding to implementation
**Created**: 2026-12-02
**Feature**: [spec.md](../spec.md)

**Statut** : spécification, plan et tâches **préparés**, aucun code. Cases cochées = vérifiées par relecture des documents ; cases non cochées = écart **déclaré**, pas oublié.

## Content Quality

- [x] Focused on user value (examiner en grand, vérifier à 100 %, trier depuis la vue)
- [x] Written for the project's own readers (vocabulaire défini : vignette, aperçu, image ajustée, pleine résolution, 100 %)
- [x] All mandatory sections completed
- [ ] No implementation details : **écart déclaré** : la spec nomme des gestes et des textes (Espace, Z, « Ajusté : n % ») car ils font partie du contrat ; les choix techniques (ImageIO, `NSScrollView`) sont **hors** de la spec, dans `research.md` et `plan.md`

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain (aucun ; les choix D1 à D8 sont **à relire**, aucun n'est bloquant : `research.md`, section 13)
- [x] Requirements are testable and unambiguous (FR-001 à FR-022, chacun relié à un test de `plan.md`)
- [x] Success criteria are measurable (SC-001 à SC-009)
- [x] Success criteria are technology-agnostic (un contrôle à la main par capture d'écran pour le 100 %)
- [x] All acceptance scenarios are defined (quatre stories)
- [x] Edge cases are identified (orientation, formats, tailles, 16 bits, fenêtre, couleur, plein écran)
- [x] Scope is clearly bounded (comparaison, zoom libre, sélection multiple, recadrage, retouche, métadonnées, IA **exclus**)
- [x] Dependencies and assumptions identified (002, 001 ; plafond **à confirmer par T004**)
- [x] **« 100 % » défini** sur écran Retina, avec ce qu'il **n'est pas** et ses limites (`research.md`, section 2)
- [x] **Vignette, aperçu, image ajustée, pleine résolution distingués** ; aucun aperçu agrandi présenté comme contrôle de netteté (FR-007, FR-009, FR-019)
- [x] Transitions, avance automatique, raccourcis et focus, états d'échec, mémoire et annulation précisés (`contracts/vue-agrandie.md`, `research.md`, sections 5, 7, 8)
- [x] Comparaison **cadrée sans être construite** : geste (`C`), photo active, avance désactivée, zoom synchronisé reporté (`research.md`, section 10)

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Stratégie de tests **proportionnée** (constitution 2.2.0) : tests ciblés, une passe complète, **six mutations** au plus sur copie jetable
- [x] Fixtures et démonstration prévues ; **cinq contrôles manuels** au plus
- [x] Aucune table, aucune écriture de fichier, aucune préférence (catalogue `v7` inchangé)
- [x] Arrêt prévu avant toute implémentation (`tasks.md`, T032)
- [ ] Écarts avec `docs/` **à signaler** : aperçu de ~2 048 px du document contre 1 600 px du code ; agrandissement du `NSScrollView` écarté (`plan.md`, Constitution Check) : **à noter dans `docs/` à la clôture si l'utilisateur valide**

## Notes

- Tout reste **à valider** par l'utilisateur avant `/speckit-implement`. Le seul point **conditionnant** est la mesure T004 (plafond de mémoire ou repli par tuiles) : elle est **prévue avant l'US2**, pas avant l'US1.
- Les cases non cochées sont des **écarts déclarés**, non des oublis.
