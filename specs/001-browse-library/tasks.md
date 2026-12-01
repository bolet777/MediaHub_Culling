---
description: "Task list for the first browse-library slice"
---

# Tasks: Parcourir une bibliothèque

**Input**: Design documents from `/specs/001-browse-library/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/parcours-bibliotheque.md, quickstart.md

**Tests**: Demandés par la spec pour la découverte, la mémoire des bibliothèques, les fichiers illisibles et l'absence d'écriture. Les tests XCTest précèdent le code qu'ils couvrent et doivent échouer avant l'implémentation. L'essai de la fenêtre reste `quickstart.md`.

**Organization**: Tâches groupées par user story. Pas de branche Git, pas d'intégration continue, pas de commit sans demande explicite.

**Statut** (2026-12-01) : toutes les tâches sont faites et la slice est clôturée, avec des limites non vérifiées (performances, volumes externes, vraies photos HEIC et WebP, EXIF et orientation). Les tests automatisés (63, `swift test`) et les essais manuels de l'utilisateur sont distincts ; voir [verification.md](verification.md).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: user story concernée
- Chaque tâche cite un chemin de fichier

## Phase 1: Setup

**Purpose**: Paquet macOS 14, sans autre application et sans distribution

- [X] T001 Créer le paquet SwiftPM macOS 14 avec les cibles `CullingCore`, `CullingMedia` et `MediaHubCulling`, les cibles de test, et la dépendance GRDB dans `Package.swift`
- [X] T002 Déclarer la sandbox, la lecture seule des fichiers choisis et les signets d'application dans `Config/MediaHubCulling.entitlements`
- [X] T003 [P] Ajouter le générateur d'images temporaires JPEG, PNG, HEIC, TIFF, GIF et WebP dans `Tests/Support/TemporaryLibrary.swift`

---

## Phase 2: Foundational

**Purpose**: Catalogue, accès au dossier et annulation, communs à toutes les stories

**⚠️ CRITICAL**: Aucune user story ne commence avant cette phase

- [X] T004 [P] Définir le type bibliothèque dans `Sources/CullingCore/Bibliotheque.swift` selon `data-model.md` : `Bibliotheque.id`, `Bibliotheque.kind` (`folder`), `Bibliotheque.name`, `Bibliotheque.bookmark`, `Bibliotheque.volumeUUID`, `Bibliotheque.lastPath`, `Bibliotheque.state`
- [X] T005 [P] Définir le type photo dans `Sources/CullingCore/Photo.swift` selon `data-model.md` : `Photo.id`, `Photo.libraryId`, `Photo.relativePath`, `Photo.fileExtension`, `Photo.byteSize`, `Photo.modifiedAt`, `Photo.state`
- [X] T006 Créer la migration `src_root` et `src_asset` dans `Sources/CullingCore/Catalog.swift`, en appliquant les contraintes de `data-model.md` pour `Bibliotheque.id`, `Bibliotheque.kind`, `Bibliotheque.name`, `Bibliotheque.bookmark`, `Bibliotheque.volumeUUID`, `Bibliotheque.lastPath` (unique), `Bibliotheque.state`, `Photo.id`, `Photo.libraryId`, `Photo.relativePath` (unique dans la bibliothèque), `Photo.fileExtension`, `Photo.byteSize`, `Photo.modifiedAt` et `Photo.state`. Un second ajout du même `Bibliotheque.lastPath` met à jour la ligne.
- [X] T007 Résoudre et rouvrir un accès de dossier dans `Sources/CullingCore/FolderAccess.swift` pour `Bibliotheque.bookmark`, `Bibliotheque.volumeUUID` et `Bibliotheque.lastPath` de `data-model.md`
- [X] T008 [P] Fournir des lots annulables hors de l'acteur principal dans `Sources/CullingMedia/WorkScheduler.swift`

**Checkpoint**: Le catalogue s'ouvre dans un dossier temporaire de test, sans fichier créé dans un dossier de photos

---

## Phase 3: User Story 1 - Choisir un dossier et voir les photos (Priority: P1) 🎯 MVP

**Goal**: Ajouter un dossier et voir ses photos apparaître dans la grille

**Independent Test**: Dossier temporaire d'environ 30 photos dans deux sous-dossiers. Les vignettes et le compteur avancent avant la fin, les RAW et sidecars n'apparaissent pas, le dossier n'est pas modifié.

### Tests for User Story 1

- [X] T009 [P] [US1] Tester la découverte imbriquée, les extensions JPEG, HEIC, PNG, TIFF, GIF et WebP, un HEIF obtenu en renommant un HEIC, le rejet des RAW, sidecars et fichiers cachés, le JPEG illisible et l'absence de changement de taille ou de date dans `Tests/CullingMediaTests/DiscoveryTests.swift`
- [X] T010 [P] [US1] Tester qu'un second ajout du même chemin conserve une seule bibliothèque dans `Tests/CullingCoreTests/LibraryIdentityTests.swift`

### Implementation for User Story 1

- [X] T011 [P] [US1] Implémenter la découverte annulable par lots dans `Sources/CullingMedia/Discovery.swift`, sans écrire dans le dossier de photos, en écrivant `Photo.relativePath`, `Photo.fileExtension`, `Photo.byteSize`, `Photo.modifiedAt` et `Photo.state` (`present` ou `unreadable`) selon `data-model.md`
- [X] T012 [P] [US1] Produire les vignettes d'environ 512 px, avec cache disque jetable, dans `Sources/CullingMedia/ThumbnailLoader.swift`
- [X] T013 [P] [US1] Construire la fenêtre et la section Bibliothèques, sans commandes des slices suivantes, dans `Sources/MediaHubCulling/LibraryWindow.swift` selon `contracts/parcours-bibliotheque.md`
- [X] T014 [US1] Afficher la grille AppKit et les vignettes visibles dans `Sources/MediaHubCulling/PhotoGrid.swift`
- [X] T015 [US1] Relier le choix explicite de dossier, le compteur, les mises à jour progressives et l'annulation à la fermeture ou au départ de la bibliothèque dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`

**Checkpoint**: L'ajout d'un dossier temporaire montre la grille. US1 est essayable sans les stories suivantes.

---

## Phase 4: User Story 2 - Sélectionner une photo et voir un aperçu (Priority: P2)

**Goal**: La sélection met à jour un aperçu et le nom de fichier, sans décision ni analyse

**Independent Test**: Vingt sélections successives dans la grille, ou, pour le test automatique, vingt demandes d'aperçu sur des fichiers temporaires.

### Tests for User Story 2

- [X] T016 [P] [US2] Tester qu'une demande d'aperçu renvoie une image et le nom, et que la demande précédente est annulée, dans `Tests/CullingMediaTests/PreviewImageTests.swift`

### Implementation for User Story 2

- [X] T017 [US2] Afficher l'aperçu et le nom dans `Sources/MediaHubCulling/PhotoPreview.swift`, en lisant `Photo.relativePath` et `Photo.state` de `data-model.md`, sans étoiles, mot-clé, personne ni analyse

**Checkpoint**: US1 et US2 fonctionnent ensemble

---

## Phase 5: User Story 3 - Retrouver la bibliothèque au relancement (Priority: P3)

**Goal**: Quitter et rouvrir retrouve les bibliothèques et les photos déjà découvertes

**Independent Test**: Enregistrer une bibliothèque et des photos, fermer la base, la rouvrir, constater les mêmes identifiants et chemins. L'essai manuel couvre le panneau système.

### Tests for User Story 3

- [X] T018 [P] [US3] Tester la réouverture du catalogue et la conservation des photos dans `Tests/CullingCoreTests/RelaunchTests.swift`

### Implementation for User Story 3

- [X] T019 [US3] Restaurer les bibliothèques au lancement dans `Sources/MediaHubCulling/LaunchRestore.swift` à partir de `Bibliotheque.bookmark` et `Bibliotheque.lastPath` de `data-model.md`
- [X] T020 [US3] Reprendre la découverte au relancement et retirer les fichiers disparus d'une bibliothèque `online` dans `Sources/CullingMedia/Discovery.swift`, selon la transition de `data-model.md`

**Checkpoint**: Un relancement sur un dossier temporaire encore présent retrouve la bibliothèque

---

## Phase 6: User Story 4 - Comprendre un dossier absent ou inaccessible (Priority: P4)

**Goal**: Un dossier absent ou refusé reste listé et expliqué, sans passer pour vide

**Independent Test**: Marquer une bibliothèque absente, constater le message et les photos indisponibles, puis la rendre de nouveau lisible.

### Tests for User Story 4

- [X] T021 [P] [US4] Tester les transitions `online`, `missing` et `inaccessible`, et la conservation des photos, dans `Tests/CullingCoreTests/AvailabilityTests.swift`

### Implementation for User Story 4

- [X] T022 [US4] Traduire un échec de résolution en `Bibliotheque.state` `missing` ou `inaccessible`, et les photos en `Photo.state` `unavailable`, dans `Sources/CullingCore/FolderAccess.swift` selon `data-model.md`
- [X] T023 [US4] Afficher les messages d'absence, de refus et de photo indisponible dans `Sources/MediaHubCulling/LibraryWindow.swift` et `Sources/MediaHubCulling/PhotoPreview.swift` selon `contracts/parcours-bibliotheque.md`

**Checkpoint**: Les quatre stories sont essayables sur un dossier temporaire

---

## Phase 7: Polish

**Purpose**: Vérifier l'essai manuel et les limites de la slice

- [X] T024 (clos le 2026-12-01 : parties clavier et relancement essayées à la main par l'utilisateur ; les limites non vérifiées restent dans `verification.md`) Exécuter `specs/001-browse-library/quickstart.md` sur un dossier temporaire et corriger les écarts dans les sources de cette slice
- [X] T025 [P] Vérifier que `Package.swift` ne dépend ni de MediaHub, ni de Facet, ni de Python, et qu'aucun fichier d'intégration continue n'a été ajouté

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: démarrage immédiat
- **Foundational (Phase 2)**: dépend de Setup, bloque toutes les stories
- **User Stories (Phase 3 à 6)**: dépendent de Foundational. Ordre prévu P1 → P2 → P3 → P4
- **Polish**: dépend des stories retenues

### User Story Dependencies

- **US1**: après Foundational. Pas de dépendance envers US2, US3 ou US4
- **US2**: le test d'image est indépendant. L'essai dans la fenêtre s'appuie sur la grille de US1
- **US3**: s'appuie sur les bibliothèques créées en US1
- **US4**: s'appuie sur la mémoire de US3 pour l'essai manuel. Le test de transitions n'a pas besoin de la fenêtre

### Within Each User Story

- Les tests échouent avant l'implémentation
- Le modèle et le catalogue précèdent la découverte
- La découverte et les vignettes précèdent la grille
- Une story est essayable avant la suivante

### Parallel Opportunities

- T003 en parallèle de T001 et T002
- T004, T005 et T008 en parallèle ; T006 et T007 ensuite
- T009 et T010 en parallèle
- T011, T012 et T013 en parallèle, puis T014, puis T015
- T016, T018 et T021 peuvent être écrits en parallèle une fois le socle prêt

---

## Parallel Example: User Story 1

```text
T009 Tests/CullingMediaTests/DiscoveryTests.swift
T010 Tests/CullingCoreTests/LibraryIdentityTests.swift
T011 Sources/CullingMedia/Discovery.swift
T012 Sources/CullingMedia/ThumbnailLoader.swift
T013 Sources/MediaHubCulling/LibraryWindow.swift
```

T011, T012 et T013 attendent que T009 et T010 échouent pour la raison attendue.

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 et Phase 2
2. Phase 3
3. Arrêter et essayer l'ajout d'un dossier temporaire
4. Ne pas poursuivre si la grille ne reste pas utilisable

### Incremental Delivery

1. US1 : choisir un dossier et voir les photos
2. US2 : aperçu
3. US3 : relancement
4. US4 : dossier absent ou inaccessible
5. Exécuter `quickstart.md`, puis supprimer le dossier temporaire

### Parallel Team Strategy

Une personne suffit. Après le socle, les tests des stories peuvent être préparés pendant qu'US1 est assemblée. Ne pas implémenter US4 avant que la restauration de US3 existe.

---

## Notes

- [P] = fichiers distincts, sans attente mutuelle
- Pas de CI ni de mécanisme de distribution dans cette slice. Le commit a été demandé explicitement une fois la slice close (2026-12-01)
- Ne pas ouvrir de bibliothèque, d'image, de sidecar ou de catalogue réels
- Les reports MediaHub, RAW, années et mois restent ceux de `research.md`
