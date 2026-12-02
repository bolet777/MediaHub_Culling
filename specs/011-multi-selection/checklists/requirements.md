# Specification Quality Checklist: Sélection multiple et actions groupées

**Purpose**: Validate specification completeness and quality before proceeding to implementation
**Created**: 2026-12-02
**Feature**: [spec.md](../spec.md)

**Statut** : slice close le 2026-12-02 ; la liste est celle de la relecture initiale des documents, **non rejouée** à la clôture (les validations de l'implémentation sont dans `verification.md`). Cases cochées = vérifiées par relecture des documents ; cases non cochées = écart **déclaré**, pas oublié.

## Content Quality

- [x] Focused on user value (trier un lot de photos et le ranger dans une collection sans toucher aux originaux)
- [x] Written for the project's own readers (vocabulaire défini : sélection, photo principale, ancre, cible, état mixte, message de résultat)
- [x] All mandatory sections completed
- [ ] No implementation details : **écart déclaré** : la spec nomme des gestes et des textes (⌘-clic, ⇧-clic, ⌘A, « Décisions variées ») car ils font partie du contrat, et trois invariants techniques (S1, `selectedPhotoID` comme photo principale, transaction) ; les choix de réalisation (règles pures, `selectAll(_:)`, `UndoManager`) sont **hors** de la spec, dans `research.md` et `data-model.md`.

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain (aucun ; les choix D1 à D6 sont **à relire** avec un défaut chacun, aucun ne bloque la rédaction : `research.md`, section 10)
- [x] Requirements are testable and unambiguous (FR-001 à FR-030, chacun relié à un test de `plan.md`)
- [x] Success criteria are measurable (SC-001 à SC-012)
- [x] Success criteria are technology-agnostic (relevés de lignes de décision et d'appartenance, empreinte du dossier, comptes d'écritures)
- [x] All acceptance scenarios are defined (quatre histoires)
- [x] Edge cases are identified (grande sélection, photo illisible ou indisponible, photo en attente de rapprochement, doublons, cible vide ou d'une photo, répétition de touche, focus dans le panneau, largeur minimale)
- [x] Scope is clearly bounded (retrait groupé, ⇧ + flèches, nouvelle collection avec la sélection, glisser-déposer, suppression, déplacement, export, métadonnées, persistance de la sélection **exclus**)
- [x] Dependencies and assumptions identified (001, 002, 005, 009, 010 ; **hypothèses AppKit à vérifier par T003**, vitesse **à mesurer par T004**)

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows (sélectionner, décider, ajouter, transitions)
- [x] Feature meets measurable outcomes defined in Success Criteria
- [ ] No implementation details leak into specification : voir l'écart déclaré ci-dessus
- [x] Garanties demandées : photo principale distincte (FR-007), flèches / raccourcis / avance (FR-009, FR-010, FR-016), vue agrandie et comparaison sans changement silencieux (FR-011, FR-012), sélection après vue, filtre, bibliothèque, actualisation (FR-013, FR-014), photo disparue (FR-018), cible fixée (FR-015), atomicité et erreurs sans succès partiel silencieux (FR-017, FR-018), « Sans décision » seulement (FR-019), état mixte (FR-021), garde de saisie et de panneau (FR-026)

## Notes

- **Découpage** : une slice, quatre histoires, **point de coupe** après l'US2 (`tasks.md`, `research.md` section 11) ; chantier **jugé borné** parce que le retrait groupé, ⇧ + flèches et « nouvelle collection » sont reportés.
- **Protections critiques** justifiant des mutations : cible fixée (G01), transaction (G02), sélection masquée (G03).
- **Non vérifié, déclaré d'avance** : VoiceOver, sélections de plus de 20 000 photos, écrans à échelle non entière, vraies photos, ⌘Z hors du focus de la grille.
