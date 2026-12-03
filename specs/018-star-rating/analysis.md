# Specification Analysis Report

Slice `018-star-rating`, 2026-12-03. Lecture seule des artefacts déjà écrits : `spec.md`, `plan.md`, `tasks.md`, `data-model.md`, `contracts/notation.md`, `research.md`, constitution. Aucun code, aucune migration, aucun commit.

| ID | Category | Severity | Location(s) | Summary | Recommendation |
|----|----------|----------|-------------|---------|----------------|
| — | — | — | — | Aucun écart bloquant. | Rien à corriger avant une implémentation future. |

T016 laisse la rangée inactive dans le panneau de groupe le temps de l'histoire 1. La tâche dit qu'T024 retire cette garde et que le comportement livré est FR-009. Ce n'est pas une contradiction de spécification.

## Coverage Summary Table

| Requirement Key | Has Task? | Task IDs | Notes |
|-----------------|-----------|----------|-------|
| FR-001 | oui | T012, T013 | rangée sous les trois boutons |
| FR-002 | oui | T003, T004, T013 | Sans note, ou 1 à 5 |
| FR-003 | oui | T010, T013, T014 | poser, remplacer, effacer, ne pas réécrire |
| FR-004 | oui | T008, T009, T011, T015, T020, T025 | caractère produit et garde |
| FR-005 | oui | T014, T024 | cible capturée avant l'écriture |
| FR-006 | oui | T003, T010, T017 | décision et note indépendantes |
| FR-007 | oui | T010, T014, T019 | pas d'avance après une note |
| FR-008 | oui | T019, T020 | photo affichée, volet actif |
| FR-009 | oui | T006, T007, T016, T021, T023, T024, T025 | mélange ; T016 est temporaire |
| FR-010 | oui | T021, T024 | un niveau, refus sans écriture |
| FR-011 | oui | T003, T021, T022 | absente dite ; erreur : rien écrit |
| FR-012 | oui | T017, T018 | relance et catalogue déjà utilisé |
| FR-013 | oui | T017, T026, T027 | dossier intact |
| FR-014 | oui | T017 | `xmp:Rating` non repris |
| FR-015 | oui | T012, T013 | texte, pas la couleur seule |
| FR-016 | oui | T012 | 1 020 × 640 |
| FR-017 | oui | T015 | rappel 1–5 et 0 |
| SC-001 | oui | T010 | trois gestes sur la même photo |
| SC-002 | oui | T017, T018 | relance |
| SC-003 | oui | T010 | dix notes, puis P avance une fois |
| SC-004 | oui | T019 | cinq notes, autre volet intact |
| SC-005 | oui | T021, T024 | mélange, alignement, annulation, refus |
| SC-006 | oui | T017, T026 | vingt photos, mêmes octets |
| SC-007 | oui | T017 | étoile de fichier, état « Sans note » |
| SC-008 | oui | T011, T008 | vingt chiffres dans un champ ; P, R, X, U intacts |
| SC-009 | oui | T005, T017 | décisions intactes, photos sans note |
| SC-010 | oui | T012 | colonne de droite, taille minimale |

## Constrained-Field Coverage

| Field (`Entity.field`) | Canonical Location | Implementing Task IDs | Coverage / Consistency Notes |
|------------------------|--------------------|-----------------------|------------------------------|
| `PhotoRating.value` | data-model.md §1 | T004 | 1 à 5, pas de 0 stocké |
| `RatingChange.photoID` | data-model.md §1 | T004, T022 | requis |
| `RatingChange.stars` | data-model.md §1 | T004, T022 | `PhotoRating` ou absence |
| `PreviousRating.photoID` | data-model.md §1 | T022 | même rôle que `RatingChange.photoID` |
| `PreviousRating.stars` | data-model.md §1 | T022 | même sens que `RatingChange.stars` |
| `cull_rating.asset_id` | data-model.md §2 | T004, T022 | clé primaire, sans clé étrangère |
| `cull_rating.stars` | data-model.md §2 | T004, T022 | même ensemble que `PhotoRating.value` |
| `cull_rating.updated_at` | data-model.md §2 | T004, T022 | inchangé si l'état demandé est déjà là |

`GroupRatingSummary` est calculé, pas stocké. T006 et T007 le couvrent. Aucune contrainte de tâche ne contredit `data-model.md`.

## Constitution Alignment Issues

Aucune. L'écart avec la colonne `stars` de `docs/02-architecture.md` est écrit dans `plan.md` et `research.md`, sections 1 et 2. La table `cull_rating` garde la note dans la famille `cull_`, sans la confondre avec une décision ou une étoile de fichier.

## Unmapped Tasks

Aucune. T001, T002, T005, T026, T027, T028, T029 et T030 portent la stratégie de tests du plan et le principe VI : inventaire de schéma, démonstration, deux mutations sur copie jetable, passe complète, essai manuel distinct, pas de commit avant validation.

## Metrics

- Exigences fonctionnelles : 17
- Critères de réussite : 10
- Tâches : 30 (US1 : 7, US2 : 2, US3 : 2, US4 : 5, préparation : 2, fondations : 7, fin : 5)
- Couverture : 27/27
- Ambiguïtés : 0
- Doublons à fusionner : 0
- Critiques : 0

## Next Actions

Aucun point critique. Les documents peuvent servir tels quels le jour où l'implémentation sera demandée. Elle n'est pas commencée.

Aucune correction proposée.
