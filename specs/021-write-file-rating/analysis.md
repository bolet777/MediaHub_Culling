# Specification Analysis Report

Slice `021-write-file-rating`, 2026-12-04. Lecture des artefacts après les tâches. Aucune implémentation. Aucun point critique.

| ID | Category | Severity | Location(s) | Summary | Recommendation |
|----|----------|----------|-------------|---------|----------------|
| A1 | Ambiguity | LOW | `research.md`, échantillon | Les six fichiers sont décrits par critère, sans chemin. | Voulu. Aucune copie tant que les chemins ne sont pas acceptés. |

## Coverage Summary Table

| Requirement Key | Has Task? | Task IDs | Notes |
|-----------------|-----------|----------|-------|
| FR-001 | oui | T009 | geste séparé de `rate` et `releaseNote` |
| FR-002 | oui | T002, T008 | quatre `EtatEcriture.kind` |
| FR-003 | oui | T003, T007 | `ValeurEcrite.etoiles` |
| FR-004 | oui | T007 | champ discordant ou EXIF : refus |
| FR-005 | oui | T005 | `ConstatPreservation.metadonneesEtrangeres` |
| FR-006 | oui | T005 | intégré prouvé, sinon refus, pas de sidecar |
| FR-007 | oui | T004, T005, T006, T012 | fabriquées d'abord, copies après accord |
| FR-008 | oui | T006, T010, T011 | sauvegarde, modification externe, restauration |
| FR-009 | oui | T001 | préparation et portes W01, W02 |
| FR-010 | oui | T005 | W08, pas de catalogue digiKam |
| SC-001 | oui | T004, T005 | quatre opérations, deux lectures |
| SC-002 | oui | T005, T013 | cinq constats, `nonVerifie` écrit |
| SC-003 | oui | T001, T012 | originaux hors de l'essai |
| SC-004 | oui | T005 | format refusé, aucun fichier latéral |
| SC-005 | oui | T008, T009 | un seul état, vérifiée après relecture |
| SC-006 | oui | T006, T010, T011 | bilan et restauration bornée |

## Constrained-Field Coverage

| Field (`Entity.field`) | Canonical Location | Implementing Task IDs | Coverage / Consistency Notes |
|------------------------|--------------------|-----------------------|------------------------------|
| `EtatEcriture.kind` | data-model.md | T002, T008 | quatre valeurs |
| `EtatEcriture.failureReason` | data-model.md | T002 | vide sauf `failed` |
| `ValeurEcrite.etoiles` | data-model.md | T003, T007 | `nil` ou 1 à 5 |
| `PreuveFormat.format` | data-model.md | T005 | jpeg, png, heic |
| `PreuveFormat.acceptee` | data-model.md | T005, T008 | faux si le compressé n'est pas identique |
| `ConstatPreservation.note` | data-model.md | T005 | deux lectures |
| `ConstatPreservation.pixels` | data-model.md | T005 | nécessaire, pas suffisant |
| `ConstatPreservation.contenuCompresse` | data-model.md | T005 | réécrit ou non comparé : format refusé |
| `ConstatPreservation.imagesAuxiliaires` | data-model.md | T005 | non vérifié : HEIC refusé |
| `ConstatPreservation.metadonneesEtrangeres` | data-model.md | T005 | modifié : pas `verified` |
| `SauvegardeEcriture.emplacement` | data-model.md | T006, T011 | hors du dossier de photos |
| `SauvegardeEcriture.restaurable` | data-model.md | T006, T010 | borne de l'annulation |

## Constitution Alignment

Aucun conflit dans les documents. Les principes III et V interdiraient d'exécuter T009, T014 ou T015 avant l'acceptation de [contracts/amendement.md](contracts/amendement.md). Cette porte reste fermée. Les essais du 2026-12-04 restent dans le principe VI ; le jalon JPEG est consigné dans [verification.md](verification.md), section 7, comme essai de l'agent, pas comme validation manuelle.

FR-011 à FR-016 décrivent la suite préparée le 2026-12-04. T008, T009 et T014 à T018 les couvrent et restent ouvertes. Elles ne sont pas implémentées.

W01 à W08 ne sont pas dupliquées. W04 est rétrécie au refus, sans sidecar.

## Unmapped Tasks

Aucune tâche faite n'est hors des exigences. L'essai JPEG synthétique et l'essai de deux copies du 2026-12-04 sont dans [verification.md](verification.md). T012, l'échantillon de six fichiers, n'a pas eu lieu et n'est pas la porte du geste JPEG.

## Metrics

- Total Requirements : 16 FR, 6 SC
- Total Tasks : 18
- Coverage : 16/16
- Ambiguity Count : 1, basse, voulue
- Duplication Count : 0
- Critical Issues Count : 0

Pas de `.specify/extensions.yml`.
