# Specification Quality Checklist: Comparer deux prises

**Purpose**: Validate specification completeness and quality before proceeding to implementation
**Created**: 2026-12-02
**Feature**: [spec.md](../spec.md)

**Statut** : slice close le 2026-12-02 (implémentée, testée, validée manuellement par l'utilisateur ; commit local). Cases cochées = vérifiées par relecture des documents ; cases non cochées = écart **déclaré**, pas oublié.

## Content Quality

- [x] Focused on user value (afficher deux prises, examiner leurs détails, décider lesquelles conserver)
- [x] Written for the project's own readers (vocabulaire défini : marque, volet, photo active, budget partagé ; termes de la 009 repris)
- [x] All mandatory sections completed
- [ ] No implementation details : **écart déclaré** : la spec nomme des gestes et des textes (`C`, Tab, « Active ») car ils font partie du contrat ; les choix techniques (contrôleur par volet, acteur de budget, limiteur) sont **hors** de la spec, dans `research.md` et `plan.md`

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain (aucun ; les choix D1 à D7 sont **à relire**, aucun n'est bloquant : `research.md`, section 10)
- [x] Requirements are testable and unambiguous (FR-001 à FR-023, chacun relié à un test de `plan.md`)
- [x] Success criteria are measurable (SC-001 à SC-011)
- [x] Success criteria are technology-agnostic (comptes d'écritures, empreinte du dossier, journal de publication, références faibles : observables sans connaître le code)
- [x] All acceptance scenarios are defined (quatre stories)
- [x] Edge cases are identified (même photo deux fois, une ou deux photos affichées, tailles et orientations différentes, fenêtre minimale, 16 bits, bibliothèque hors ligne)
- [x] Scope is clearly bounded (zoom synchronisé, sélection multiple, trois photos ou plus, prises proches, similarité, mesure de netteté, IA, retouche, nouveaux formats **exclus**)
- [x] Dependencies and assumptions identified (002, 009 ; **budget partagé à confirmer par T004**)
- [x] **Décisions sur l'active seulement**, **inactive jamais modifiée par un geste de l'active** (FR-005, FR-015, SC-002, invariant C9)
- [x] **Avance automatique définie** : inactive pendant la comparaison, valeur non modifiée, seule règle de la 002 qui change (FR-016, SC-003)
- [x] **Flèches, Tab, `C`, Échap, Espace, pointeur** définis, avec la garde (`contracts/comparaison.md`, section 1)
- [x] **Mémoire** : budget partagé, un seul décodage, refus chiffré sans éviction, annulation, libération, résultats périmés par volet (FR-013, FR-014, `research.md`, section 3, `data-model.md`, section 3) ; **aucun aperçu agrandi présenté comme 100 %** (FR-011)
- [x] **Photo absente ou illisible** sans rendre l'autre volet inutilisable (FR-017, SC-007)
- [x] Reports **dits** avec leur raison (`research.md`, section 8)
- [x] **Mémoire réelle à deux volets mesurée (T004, 2026-12-02, machine de 64 Go)** : budget 100 Mpx conservé, aucun arrêt ; **le budget n'est pas une garantie de mémoire réelle** ; rien mesuré sur une machine plus modeste (`research.md`, section 3 ; `verification.md`, § 4)

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] Tests proportionnés : ciblés, une passe complète, **quatre** mutations ciblées justifiées (`plan.md`)
- [x] Démonstration facile : une commande de préparation, **cinq** contrôles manuels (`quickstart.md`)
- [ ] Écart avec `docs/` : aucun nouveau à signaler **sauf** si T004 change le budget (à noter alors dans `docs/README.md` à la clôture)

## Notes

- Items non cochés : déclarés ci-dessus ; aucun ne bloque `/speckit-implement` à l'exception de la **décision de T004** pour l'US2.
