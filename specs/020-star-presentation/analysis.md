# Specification Analysis Report

Slice `020-star-presentation`, 2026-12-03. Lecture seule des artefacts, avant le code. Aucun point critique. L'implémentation suit.

| ID | Category | Severity | Location(s) | Summary | Recommendation |
|----|----------|----------|-------------|---------|----------------|
| A1 | Ambiguity | LOW | spec.md FR-002, contrat | « le nom du choix » et le titre court de la barre sont le même texte (`choiceTitle`). | Garder `NoteFilterText.choiceTitle`. Pas de second libellé. |

## Coverage Summary Table

| Requirement Key | Has Task? | Task IDs | Notes |
|-----------------|-----------|----------|-------|
| FR-001 | oui | T004 | bouton et sept choix |
| FR-002 | oui | T004, T005 | nom du choix, filtre existant |
| FR-003 | oui | T004, T005 | seul retrait |
| FR-004 | oui | T005 | liste fermée, pas de raccourci |
| FR-005 | oui | T002, T009 | trois apparences |
| FR-006 | oui | T009, T010 | clé déjà calculée |
| FR-007 | oui | T009 | bande non cliquable |
| FR-008 | oui | T009 | pastille sur l'image |
| FR-009 | oui | T007, T009, T011 | pas de rechargement, tests de grille et de raccourcis |
| FR-010 | oui | T001, T012 | rien écrit, commande inchangée |
| SC-001 | oui | T003, T004 | bouton lisible |
| SC-002 | oui | T003, T005 | retrait |
| SC-003 | oui | T006, T007 | sans note distinct de à vérifier |
| SC-004 | oui | T007, T009 | sous l'image |
| SC-005 | oui | T007, T009, T011 | clic inerte, raccourcis existants |
| SC-006 | oui | T007, T011 | défilement et sélection |
| SC-007 | oui | T012 | la passe existante surveille les fichiers |

## Constrained-Field Coverage

| Field (`Entity.field`) | Canonical Location | Implementing Task IDs | Coverage / Consistency Notes |
|------------------------|--------------------|-----------------------|------------------------------|
| `NoteBand.kind` | data-model.md | T002 | `stars` ou `review` seulement |
| `NoteBand.filledCount` | data-model.md | T002, T006 | 0 à 5, 0 n'est pas « À vérifier » |
| `NoteBand.accessibilityLabel` | data-model.md | T002, T006 | quatre formulations |

## Constitution Alignment Issues

Aucune. Pas d'écriture, pas de table, pas de sandbox, essais temporaires, une seule passe complète prévue.

## Unmapped Tasks

Aucune. T011 à T013 sont la fin de livraison demandée.

## Metrics

- Exigences fonctionnelles : 10. Critères de succès : 7. Tous couverts.
- Tâches : 13.
- Couverture : 17/17.
- Ambiguïtés : 1, basse, résolue par le titre existant.
- Doublons : 0.
- Points critiques : 0.

Pas de `.specify/extensions.yml`.
