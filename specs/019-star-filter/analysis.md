# Specification Analysis Report

Slice `019-star-filter`, 2026-12-03. La lecture et le filtre sont clos sur les tests automatisés. Les cinq contrôles manuels ne sont pas faits. Les tâches W restent bloquées.

Mise à jour après les deux précisions acceptées : une absence ancienne de `cull_rating` n'est pas un effacement ; les notes rejetées, invalides, contradictoires et illisibles ont l'état « À vérifier » et restent dans la bibliothèque ; « Reprendre la note du fichier » retire l'intention sans écrire. A1 est clos : la valeur relue en échec est gardée dans `src_file_rating`, ce n'est pas une seconde intention.

| ID | Category | Severity | Location(s) | Summary | Recommendation |
|----|----------|----------|-------------|---------|----------------|
| C1 | Constitution | CRITICAL si exécutée | `tasks.md` W01–W08, principe III | L'écriture contredit la constitution actuelle. | Ne pas exécuter W. L'amendement de `research.md` reste une proposition. |
| C2 | Constitution | CRITICAL si exécutée | principe V, entitlements | Un sidecar ou une écriture intégrée demande un droit que la sandbox n'a pas. | W02 reste bloquée. Les signets de lecture ne sont pas un droit d'écriture. |
| A1 | Ambiguity | résolu | `src_file_rating` | La valeur connue survit à une relecture échouée dans la table de lecture, pas comme intention. | Clos par la livraison de lecture. |
| U1 | Underspec | LOW | rapprochement | L'effacement entre dans le rapprochement existant (T007) sans nouveau numéro de preuve. | Garder les champs facultatifs, comme la note de la slice 018, pour que les anciens journaux se lisent. |

La livraison T002–T020 ne demande pas d'écriture. C1 et C2 ne bloquent pas cette livraison. Ils bloquent la phase W.

## Coverage Summary Table

| Requirement Key | Has Task? | Task IDs | Notes |
|-----------------|-----------|----------|-------|
| FR-001 | oui | T002, T006, T008, T010 | note affichée |
| FR-002 | oui | T003, T006, T010 | effacement qui ne revient pas |
| FR-003 | oui | T006, T010 | suivi ou conflit, sans écriture |
| FR-004 | oui | T003, T007, T009 | notes 018 et rapprochement |
| FR-005 | oui | T004, T005 | `xmp:Rating`, sidecar, contrôles |
| FR-006 | oui | T011, T012 | sept choix, « À vérifier » à part |
| FR-007 | oui | T012, T013, T014 | vue exclusive, barre, relancement |
| FR-008 | oui | T015, T016 | sélection et groupe |
| FR-009 | oui | T001, T017, T020 | rien écrit, inspection faite |
| FR-010 | hors livraison | W03–W07 | bloqué par C1 et C2 |
| FR-011 | oui | T012 | pas de collection, pas de constructeur |
| SC-001 | oui | T010 | fichier contre intention |
| SC-002 | oui | T010 | effacement et conflit |
| SC-003 | oui | T011 | périmètre de « Sans note » |
| SC-004 | oui | T013, T014 | barre et vues |
| SC-005 | oui | T015 | sélection |
| SC-006 | oui | T017, T020 | décisions et octets |
| SC-007 | oui | W07, contrat d'écriture | documenté, non exécuté |

## Constitution Alignment

Lecture et filtre : conformes aux principes III, IV, V et VI. Les tests prévus sont synthétiques. Le dossier recopié n'entre pas dans les tests.

Écriture : non conforme tant que l'amendement n'est pas accepté et que la sandbox n'est pas changée dans une slice qui le dit. Les documents ne présentent pas cette écriture comme autorisée.

## Metrics

- Exigences fonctionnelles : 11. Couvertes pour la livraison : 10. FR-010 est spécifié et exclu de l'exécution.
- Tâches de livraison ouvertes : T002–T020. T001 est fait.
- Tâches W : 8, toutes bloquées.
- Marqueurs de clarification dans la spécification : 0.
