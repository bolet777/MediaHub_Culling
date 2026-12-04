# Tasks: Montrer les étoiles sur la grille

**Input**: `specs/020-star-presentation/` — plan, spec, research, data-model, contracts, quickstart

**Prerequisites**: le filtre et `displayedRatingKey` de la slice 019

**Tests**: demandés. Ciblés d'abord, une passe complète et une compilation à la fin.

**Organization**: US1 le bouton, US2 la bande. Les deux sont P1. US2 peut suivre US1 parce que la barre est déjà là ; chacune se vérifie seule.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

**Purpose**: rien à créer. Le projet, la grille et le filtre existent.

- [X] T001 Confirmer qu'aucune table, aucun entitlement et aucun script d'ouverture ne sont ajoutés (`Package.swift`, `Config/MediaHubCulling.entitlements`, `Scripts/run-app.sh` inchangés)

## Phase 2: Foundational

**Purpose**: la traduction visuelle de la clé, partagée par les tests et la cellule. Pas un nouveau calcul de note.

- [X] T002 Définir `NoteBand` dans `Sources/MediaHubCulling/NoteFilterSection.swift` : `NoteBand.kind` vaut `stars` ou `review`, `NoteBand.filledCount` vaut 0 à 5 pour `stars` seulement, `NoteBand.accessibilityLabel` vaut « Sans note », « 1 étoile », « n étoiles » ou « À vérifier » (`data-model.md`, ces trois champs). Clé absente ou 0 → cinq vides ; 1 à 5 → ce nombre ; négative → `review`.

## Phase 3: User Story 1 - Choisir les étoiles depuis le haut (Priority: P1)

**Goal**: le bouton « Étoiles » ouvre les sept choix existants, montre le choix actif par son nom, et se retire par « Retirer le filtre ».

**Independent Test**: choisir « Au moins 3 étoiles » filtre comme la section « NOTES ». Le bouton porte ce nom. « Retirer le filtre » le ramène à « Étoiles ». La liste des mots-clés se ferme.

### Tests

- [X] T003 [P] [US1] Le bouton, le choix actif et « Retirer le filtre » tiennent dans la fenêtre minimale, dans `Tests/MediaHubCullingTests/StarLayoutTests.swift`

### Implementation

- [X] T004 [US1] Ajouter le menu après « Mots-clés » dans `Sources/MediaHubCulling/KeywordFilterBar.swift`. Fermé, il dit « Étoiles » ou le titre du choix. Ouvert, il reprend les sept titres et les nombres de `noteFilterCounts`. Pas de `fixedSize` vertical.
- [X] T005 [US1] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, `applyNoteFilter` ne fait rien sans bibliothèque et ferme la liste des mots-clés. Le retrait reste `clearNoteFilter`.

**Checkpoint**: le filtre existant se choisit et se retire depuis le haut de la grille.

## Phase 4: User Story 2 - Lire la note sous la vignette (Priority: P1)

**Goal**: chaque vignette montre la clé déjà calculée, sous l'image, sans lecture ni souscription.

**Independent Test**: les clés 4, 0 et -1 donnent quatre étoiles, cinq vides et « À vérifier ». Changer une clé ne reconfigure pas les autres cellules et ne déplace pas le défilement. La pastille reste sur l'image.

### Tests

- [X] T006 [P] [US2] Traduction des clés dans `Tests/MediaHubCullingTests/NoteBandTests.swift`, selon `NoteBand.kind`, `NoteBand.filledCount` et `NoteBand.accessibilityLabel`
- [X] T007 [P] [US2] Bande, pastille, mise à jour sans rechargement et défilement stable dans `Tests/MediaHubCullingTests/StarGridTests.swift`

### Implementation

- [X] T008 [US2] Ajouter le cuivre AppKit à côté de la pêche dans `Sources/MediaHubCulling/Theme.swift`
- [X] T009 [US2] Dans `Sources/MediaHubCulling/PhotoGrid.swift`, agrandir la cellule de la bande (18 points, écart 4) sans couvrir l'image. Peindre `NoteBand` reçu. La bande ignore les clics et le clavier. Mettre à jour seulement les cellules visibles dont la clé change.
- [X] T010 [US2] Passer `displayedRatingKeys` depuis `Sources/MediaHubCulling/LibraryWindow.swift`. Aucune observation nouvelle.

**Checkpoint**: noter ou reprendre la note du fichier change la bande parce que la clé publiée change.

## Phase 5: Polish

- [X] T011 Tests ciblés : `NoteBandTests`, `StarGridTests`, `StarLayoutTests`, puis `NoteFilterModelTests`, `DecisionGridTests`, `GridScrollTests`, `RatingShortcutTests`
- [X] T012 Une passe `swift test` et une compilation `swift build`. Pas de mutation. Pas de lancement sur une bibliothèque réelle.
- [X] T013 Écrire `specs/020-star-presentation/verification.md`. Les trois contrôles de `quickstart.md` restent non faits.

## Dependencies

- T002 bloque T006 et T009
- T004 et T005 après T002, en séquence sur des fichiers différents de T008
- T009 après T002 et T008
- T010 après T009
- T003 peut être écrit avec T004
- T011 après T005 et T010
- T012 après T011
- T013 après T012

US1 et US2 ne partagent pas de fichier sauf `NoteFilterSection.swift` (T002 seulement).

## Parallel

- T003 et T006 portent sur des fichiers de test différents
- T004 et T008 portent sur des fichiers différents, après T002

## Strategy

Le bouton d'abord : il réutilise le filtre et se vérifie sans la bande. La bande ensuite : elle ne change pas le filtre. Pas d'arrêt entre les deux. Pas de commit.

## Notes

- Pas de mutation : aucune protection critique nouvelle.
- Les trois contrôles manuels ne font pas partie des tâches d'implémentation. L'utilisateur les valide le 2026-12-04, à part des tests du 2026-12-03. T001 à T013 sont closes.
