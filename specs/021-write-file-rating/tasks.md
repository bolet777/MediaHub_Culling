# Tasks: Écrire la note dans le fichier

**Input**: `specs/021-write-file-rating/` — plan, spec, research, data-model, contracts, quickstart

**Prerequisites**: slices 018 et 019. Inspection et tâches W01 à W08 : [019-star-filter/tasks.md](../019-star-filter/tasks.md). Ne pas les recopier.

**Tests**: demandés pour l'essai. Aucun n'est lancé par cette préparation.

**Organization**: US1 l'essai, US2 les quatre états et le geste, US3 la restauration. US1 est le seul jalon avant l'interface.

**Clôture du 2026-12-04** : [verification.md](verification.md), section 10. Validation manuelle distincte des tests : le retest 4 → 2 → 4 passe. Les autres gestes de `quickstart.md` ne sont pas rapportés. T012 reste ouverte. JPEG pris en charge seulement. PNG, HEIC, HDR, images auxiliaires et photothèque personnelle en écriture restent hors de cette validation.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

**Purpose**: confirmer que la préparation n'ouvre aucun droit.

- [X] T001 Confirmer que `Config/MediaHubCulling.entitlements`, `.specify/memory/constitution.md` et `Scripts/run-app.sh` sont inchangés. W01 et W02 restent des portes, décrites dans `specs/021-write-file-rating/contracts/amendement.md`, non exécutées.

## Phase 2: Foundational

**Purpose**: les valeurs que l'essai et le geste partagent. Pas une table nouvelle.

- [X] T002 Définir `EtatEcriture.kind` et `EtatEcriture.failureReason` dans `Sources/CullingMedia/RatingFileWrite.swift`, selon `data-model.md`.
- [X] T003 Définir `ValeurEcrite.etoiles` dans `Sources/CullingMedia/RatingFileWrite.swift`, selon `data-model.md`. `nil` ou 1 à 5, jamais un rejet.

## Phase 3: User Story 1 - Prouver le format (Priority: P1)

**Goal**: accepter ou refuser l'écriture intégrée sans interface.

**Independent Test**: images fabriquées seulement. Lecture, écriture, remplacement, effacement, deux relectures, cinq constats, interruption et restauration. Aucune copie personnelle.

### Tests

- [X] T004 [US1] Écrire `Tests/CullingMediaTests/RatingWriteProbeTests.swift` : images fabriquées sous `/tmp`, deux lectures dont `exiftool` déjà installé, sans le mettre à jour.

### Implementation

- [X] T005 [US1] Dans `Sources/CullingMedia/RatingFileWrite.swift`, produire `PreuveFormat.format`, `PreuveFormat.acceptee` et les cinq constats `ConstatPreservation.note`, `ConstatPreservation.pixels`, `ConstatPreservation.contenuCompresse`, `ConstatPreservation.imagesAuxiliaires`, `ConstatPreservation.metadonneesEtrangeres` (`data-model.md`, `contracts/essai.md`). Réutilise W03, W06 et W08 : JPEG à prouver, PNG et HEIC refusés tant que la preuve manque, DNG hors essai, pas de sidecar.
- [X] T006 [US1] Dans le même essai, enregistrer `SauvegardeEcriture.emplacement` hors du dossier d'images et `SauvegardeEcriture.restaurable` (`data-model.md`). Couvre l'interruption et le fichier modifié, W05.

**Checkpoint**: aucun format n'est accepté sans compte rendu. Les six copies de `research.md` attendent un accord et ne font pas partie de ce jalon.

## Phase 4: User Story 2 - Écrire seulement la note demandée (Priority: P1)

**Goal**: un geste explicite, quatre états, après au moins un format accepté.

**Independent Test**: sans demande, `EtatEcriture.kind` reste `local`. « Vérifiée » exige la relecture. « Sans note » n'écrit pas un rejet.

### Tests

- [X] T007 [US2] Dans `Tests/CullingMediaTests/RatingWriteProbeTests.swift`, couvrir `ValeurEcrite.etoiles` à `nil` et de 1 à 5, un champ discordant, et un `Rating` EXIF présent qui refuse l'écriture.

### Implementation

- [X] T008 [US2] Afficher l'état d'écriture sur une ligne distincte des étoiles, dans `Sources/MediaHubCulling/DecisionCommandBar.swift`. `verified` nomme la valeur écrite et signale une note locale différente ou un fichier dont la taille ou la date a changé. Le geste « Écrire dans le fichier » et « Annuler l'écriture » sont présents. PNG, HEIC et les autres variantes répondent `formatRefused`.
- [X] T009 [US2] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, l'écriture part seulement du geste. `rate` et `releaseNote` ne l'appellent pas. Un second clic ne lance pas une seconde tâche. L'écriture attend la découverte et l'indexation.

**Checkpoint**: noter, filtrer et reprendre la note du fichier n'écrivent rien.

## Phase 5: User Story 3 - Restaurer un seul fichier (Priority: P2)

**Goal**: une annulation bornée au fichier écrit.

**Independent Test**: la restauration remet les octets et `EtatEcriture.kind` à `local`. Les décisions et la note locale ne changent pas.

### Tests

- [X] T010 [US3] Dans `Tests/CullingMediaTests/RatingWriteProbeTests.swift`, un fichier modifié avant remplacement n'est pas remplacé ; une annulation ne restaure que si `SauvegardeEcriture.restaurable` est vrai.

### Implementation

- [X] T011 [US3] Dans `Sources/CullingMedia/RatingFileWrite.swift`, refuser le remplacement quand la taille, la date ou la note ont changé depuis l'affichage, et restaurer depuis `SauvegardeEcriture.emplacement` lorsque la vérification échoue après remplacement (`data-model.md`).

**Checkpoint**: le bilan nomme le fichier et l'état. Les autres photos ne bougent pas.

## Phase 6: Polish

- [ ] T012 L'échantillon de six fichiers de `contracts/essai.md` n'a pas eu lieu. Il n'est pas la porte du geste JPEG : le jalon des deux copies est déjà consigné. PNG et HEIC y restent refusés. Pas d'original.
- [X] T013 Écrire `specs/021-write-file-rating/verification.md` seulement après les essais réellement lancés. Distinguer tests, contrôles manuels et garanties `nonVerifie`.

## Phase 7: Suite — geste, sauvegarde, identité

**Purpose**: relier le mécanisme déjà prouvé à l'application. Rien de cette phase ne démarre avant l'acceptation conjointe du texte et de la sandbox dans `contracts/amendement.md`.

- [X] T014 Migration `v12-cull-file-write` : table `cull_file_write` (`intent`, `temp_name`) et colonne nullable `src_root.write_bookmark`. `v9-src-root-hidden` reste le dernier identifiant au tri alphabétique. `cull_rating` n'est pas l'état d'écriture.
- [X] T015 Signet d'écriture sans `.securityScopeAllowOnlyReadAccess`, stocké dans `write_bookmark`. `makeGrant` garde la lecture seule. Entitlement `files.user-selected.read-write`. Un signet de lecture n'est pas promu.
- [X] T016 Après `verified` ou une restauration adoptée, `size`, `mtime` et `src_file_obs` sont mis à jour sur le même `src_asset.id`. `cull_decision`, `cull_member`, `cull_rating` et `cull_collection` restent. `ai_technical` n'est pas effacé : la taille et la date différentes rendent les nombres périmés.
- [X] T017 Reprise `pending` avant la découverte. Une restauration est journalisée avant le remplacement : une coupure après les octets remis reprend sur le même identifiant. Sauvegarde hors du dossier de photos. Une lecture impossible ne réécrit pas la sauvegarde.
- [X] T018 Tests sur catalogues et JPEG synthétiques : migration, droits distincts, geste séparé de `rate`, même identifiant après écriture et restauration, décisions et collections, indicateurs périmés, reprise, second clic ignoré. ExifTool reste dans les essais de sonde.

**Checkpoint**: sans l'acceptation, T014 à T018 restent ouvertes et le code de production ne change pas.

## Dependencies

- T002 et T003 avant T005
- T004 avant T005
- T005 et T006 ferment US1
- T008 et T009 après la preuve JPEG et après l'acceptation de `contracts/amendement.md`
- T007 suit T004 : même fichier de test, donc pas en parallèle.
- T011 après T006
- T012 n'est pas une porte de T008
- T013 en dernier pour le jalon d'essai
- T014 à T018 après l'acceptation de `contracts/amendement.md`, et après T005

## Parallel

- Aucune tâche de code ne part pendant cette préparation.
- Plus tard, T002 puis T004. US2 n'a pas de fichier distinct à écrire en parallèle de l'essai.

## Strategy

Le jalon JPEG sans interface est consigné le 2026-12-04 par les essais de l'agent. L'amendement et la sandbox sont appliqués. La slice est close le même jour avec les réserves de `verification.md`, section 10.

## Notes

- Pas de mutation dans cette préparation. Une mutation ultérieure, sur copie jetable du dépôt, peut viser seulement « échec présenté comme succès » et « original de copie remplacé ».
- W01 à W08 ne sont pas recochées ici. W04 est rétrécie : refus, pas sidecar.
