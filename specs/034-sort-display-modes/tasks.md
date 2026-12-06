---
description: "Tâches pour le tri et les modes d'affichage"
---

# Tasks: Tri et modes d'affichage

**Input**: Design documents from `/specs/034-sort-display-modes/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/ordre.md](contracts/ordre.md), [contracts/affichage.md](contracts/affichage.md), [quickstart.md](quickstart.md)

**Tests**: demandés par la spécification (SC-001 à SC-007). Écrire le test qui échoue avant le code qu'il couvre.

**Organization**: US1 = sens du tri. US2 = liste. US3 = fenêtre étroite, vide, grande bibliothèque, non-régression. US2 suit US1 : les deux touchent `MediaHubCullingApp.swift`, `FilterBar.swift` et `PhotoGrid.swift`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: autre fichier, sans dépendance vers une tâche inachevée de la même phase
- **[Story]**: US1, US2, US3 dans les phases histoires

## Path Conventions

`Sources/CullingCore/`, `Sources/MediaHubCulling/`, `Tests/CullingCoreTests/`, `Tests/MediaHubCullingTests/`. Ne pas modifier `Scripts/run-app.sh`, `Scripts/install-app.sh`, `Sources/MediaHubCulling/Theme.swift`, ni `Sources/CullingCore/FilterCriteria.swift`.

## Phase 1: Setup

**Purpose**: Vérifier que le code encore en place est celui décrit par le plan, avant d'écrire.

- [x] T001 Relire `Catalog.fetchPhotos` dans `Sources/CullingCore/Catalog.swift`, `recomputeDisplayedPhotos` dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, et `testThereIsNoSortOrDisplayControlAnywhere` dans `Tests/MediaHubCullingTests/FilterBarLayoutTests.swift`. Si l'ordre SQL, le filtre qui conserve l'ordre, ou l'interdiction des libellés a changé depuis [research.md](research.md), ajouter un paragraphe d'écart en tête de ce fichier. T001 ne change pas le comportement.

---

## Phase 2: Foundational (ordre et préférences purs)

**Purpose**: La comparaison, l'inverse exact, et la lecture des valeurs absentes ou illisibles, sans interface.

**⚠️ CRITICAL**: aucune histoire avant la fin de cette phase.

- [x] T002 Écrire `Tests/CullingCoreTests/LibraryOrderTests.swift`, qui échoue tant que le type n'existe pas : paires `A.jpg` / `a.jpg`, `e.jpg` / `é.jpg`, `2020/b.jpg` / `2021/a.jpg`, `a/b.jpg` / `B/a.jpg` ; l'inverse exact ; une valeur absente ou inconnue lue comme le défaut, sans être réécrite ; 20 000 chemins inversés sans image. Citer [data-model.md](data-model.md) `LibrarySortDirection.value`, `LibraryDisplayMode.value`, `LibraryPresentationPreference.sortDirection`, `LibraryPresentationPreference.displayMode`, `LibraryPresentationPreference.scope`.
- [x] T003 Implémenter `Sources/CullingCore/LibraryPresentation.swift` jusqu'à faire passer T002 : comparaison de [data-model.md](data-model.md) `LibraryPathOrder`, et normalisation de `LibrarySortDirection.value`, `LibraryDisplayMode.value`, `LibraryPresentationPreference.sortDirection`, `LibraryPresentationPreference.displayMode`, `LibraryPresentationPreference.scope`. Un catalogue temporaire prouve que l'ordre de `fetchPhotos` coïncide avec la fonction pure sur ces paires. Le chemin chaud de l'application n'utilise pas cette fonction pour réordonner.

**Checkpoint**: l'ordre pur est vert, sans bouton ni liste.

---

## Phase 3: User Story 1 — Sens du tri (Priority: P1) 🎯 MVP

**Goal**: **Trier** inverse tout le résultat déjà filtré, garde la sélection, révèle la photo principale, et mémorise le sens pour toutes les bibliothèques.

**Independent Test**: recherche et filtre actifs, Décroissant puis Croissant, même ensemble, menu marqué, sélection intacte, préférence relue par un nouveau modèle sur une suite temporaire.

- [x] T004 [P] [US1] Écrire `Tests/MediaHubCullingTests/LibraryPresentationModelTests.swift`, en échec : avec recherche et filtres, les deux sens gardent le même ensemble et inversent l'ordre entier ; bibliothèque, collection manuelle, collection intelligente, personne et période ; la sélection et la photo principale restent ; `pendingViewChange` n'est pas armé ; la clé `librarySortDirection` survit à un nouveau modèle et à un changement de bibliothèque. Citer [data-model.md](data-model.md) `DisplayedResult.photos`, `DisplayedResult.order`, `LibraryPresentationPreference.sortDirection`, `LibraryPresentationPreference.scope`.
- [x] T005 [US1] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, lire et écrire `librarySortDirection` sur le `UserDefaults` injecté, et inverser `displayedPhotos` à la fin de `recomputeDisplayedPhotos` sans armer `pendingViewChange`. Faire passer T004. Citer [data-model.md](data-model.md) `DisplayedResult.photos`, `DisplayedResult.order`, `LibraryPresentationPreference.sortDirection`, `LibraryPresentationPreference.scope`.
- [x] T006 [P] [US1] Dans `Tests/MediaHubCullingTests/FilterBarLayoutTests.swift`, remplacer l'interdiction du libellé « Trier » et de `sort-button` : le bouton est à droite de `filters-button`, menu **Croissant** / **Décroissant**, entrée courante marquée, Échap sans changement, ouvrir **Trier** abandonne un brouillon de filtres. « Affichage » et `density-button` restent absents à cette phase. Consigner dans le commentaire du test que la règle de la slice 026 change ici.
- [x] T007 [US1] Ajouter le bouton et le volet **Trier** dans `Sources/MediaHubCulling/FilterBar.swift`, et retirer du commentaire de `Sources/MediaHubCulling/LibraryWindow.swift` la phrase qui interdit **Trier**. Métriques et couleurs de [contracts/affichage.md](contracts/affichage.md). Faire passer T006.
- [x] T008 [P] [US1] Écrire `Tests/MediaHubCullingTests/LibraryPresentationGridTests.swift`, en échec : après inversion, l'ordre des cellules suit `displayedPhotos` ; la photo principale, identifiant inchangé, est ramenée à l'écran si elle ne l'était pas ; si elle est déjà entièrement visible, le décalage ne change pas ; sans sélection, aucune photo n'est choisie.
- [x] T009 [US1] Dans `Sources/MediaHubCulling/PhotoGrid.swift`, un jeton de présentation appelle `scrollIntoView` sur l'index courant de la principale, sans retirer le garde-fou `primaryChanged` des autres `reflect`. Faire passer T008.

**Checkpoint**: le tri se vérifie sans la liste.

---

## Phase 4: User Story 2 — Liste (Priority: P1)

**Goal**: **Affichage** passe de la grille à des lignes compactes, avec les gestes déjà livrés, et mémorise le mode.

**Independent Test**: bascule liste / vignettes, sélection conservée, ⌘A, plage, flèches, vue agrandie, étoiles, décision, glisser vers une collection manuelle, dépôt intelligent refusé, préférence relue.

- [x] T010 [P] [US2] Écrire `Tests/MediaHubCullingTests/LibraryListTests.swift`, en échec : ligne avec vignette, nom, étoiles et décision ; une colonne pour les flèches ; ⌘A et plage sur tout le résultat ; glisser-déposer de la sélection ; les demandes de vignette restent bornées par les cellules affichées et réutilisent le `ThumbnailRequest` de la grille ; le mode `list` survit au relancement. Citer [data-model.md](data-model.md) `ListRow.thumbnail`, `ListRow.fileName`, `ListRow.stars`, `ListRow.decision`, `LibraryDisplayMode.value`, `LibraryPresentationPreference.displayMode`.
- [x] T011 [US2] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, lire et écrire `libraryDisplayMode` selon [data-model.md](data-model.md) `LibraryPresentationPreference.displayMode` et `LibraryDisplayMode.value`. Le mode ne change ni l'ensemble ni l'ordre. Faire passer la partie préférence de T010.
- [x] T012 [US2] Dans `Sources/MediaHubCulling/PhotoGrid.swift`, ajouter la disposition à une colonne et `PhotoListItem` (vignette, nom tronqué, bande d'étoiles, décision, mêmes chargement et `cancelLoading`). `GridMetrics.columns(forWidth:)` reste celui des vignettes ; les flèches de la liste passent `columns: 1`. Faire passer T010. Citer [data-model.md](data-model.md) `ListRow.thumbnail`, `ListRow.fileName`, `ListRow.stars`, `ListRow.decision`.
- [x] T013 [US2] Ajouter le bouton **Affichage**, son volet et l'icône grille ou liste dans `Sources/MediaHubCulling/FilterBar.swift`. Mettre à jour `Tests/MediaHubCullingTests/FilterBarLayoutTests.swift` : `display-button` présent, libellé « Affichage » admis, `density-button` toujours absent. Ajuster le commentaire de `Sources/MediaHubCulling/LibraryWindow.swift`.

**Checkpoint**: la liste et le tri fonctionnent ensemble.

---

## Phase 5: User Story 3 — Limites et non-régression (Priority: P2)

**Goal**: Fenêtre minimale, résultat vide, gros résultat sans décodage, clavier et libellés, grille et en-tête inchangés au sens croissant en vignettes.

**Independent Test**: 1 020 × 640 ; filtre à zéro photo ; libellés d'accessibilité ; les tests de grille déjà verts sur le parcours croissant / vignettes.

- [x] T014 [P] [US3] Étendre `Tests/MediaHubCullingTests/FilterBarLayoutTests.swift` et `Tests/MediaHubCullingTests/LibraryListTests.swift` : à 1 020 × 640 les deux boutons sont entiers ; une ligne garde vignette, étoiles et décision, le nom encaisse ; résultat vide, menus utilisables, sélection vide ; les valeurs accessibles énoncent le choix, le nom, les étoiles et la décision ; sens croissant et vignettes, la grille garde `GridMetrics`.
- [x] T015 [US3] Ajuster la compression du nom dans `Sources/MediaHubCulling/PhotoGrid.swift` et le passage à la ligne déjà prévu par `FilterSearchRow` dans `Sources/MediaHubCulling/FilterBar.swift`, jusqu'à faire passer T014. Pas de nouvelle taille minimale de fenêtre.

**Checkpoint**: les trois histoires sont vérifiables séparément.

---

## Phase 6: Polish

**Purpose**: Clôture proportionnée. Pas de campagne de mutations.

- [x] T016 Vérifier que le diff ne touche pas `Scripts/run-app.sh`, `Scripts/install-app.sh`, `Sources/MediaHubCulling/Theme.swift`, ni `Sources/CullingCore/FilterCriteria.swift`.
- [x] T017 Depuis la racine du dépôt (`Package.swift`), une passe `swift build` et une passe `swift test`. Les répéter seulement si une modification ou un échec le justifie.
- [x] T018 Rédiger `specs/034-sort-display-modes/verification.md` : tests automatisés, essai manuel de [quickstart.md](quickstart.md), limites non vérifiées. Ne pas cocher l'essai manuel à la place de la personne. Ne pas installer dans `/Applications`. Le commit de la slice attend sa validation, selon la constitution.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)** : rien avant.
- **Foundational (Phase 2)** : après T001. Bloque les histoires.
- **US1 (Phase 3)** : après la phase 2.
- **US2 (Phase 4)** : après US1, à cause des fichiers partagés.
- **US3 (Phase 5)** : après US2.
- **Polish** : après US3.

### User Story Dependencies

- **US1** : après T003. Aucune dépendance à la liste.
- **US2** : le type de mode existe dès T003, mais le bouton et le modèle partagent les fichiers de US1. En pratique, après T009.
- **US3** : après la liste et les deux boutons.

### Within Each User Story

- Le test échoue avant le code qui le fait passer.
- US1 : modèle (T005) avant le bouton (T007) et avant la révélation (T009).
- US2 : préférence (T011) et liste (T012) avant le bouton qui les expose (T013). T012 et T011 touchent des fichiers différents : T012 peut suivre T010 sans attendre T011, T013 attend les deux.

### Parallel Opportunities

- T004 et T006, puis T008, sont des fichiers de tests distincts. T006 et T008 n'attendent pas T005. T004 non plus.
- T010 est un nouveau fichier : il peut s'écrire dès la phase 2 terminée, en parallèle de US1, s'il ne compile qu'une fois le mode exposé. Le garder dans la phase US2 évite un test qui ne compile pas encore.
- T014 étend des fichiers de tests déjà créés : après T013.

---

## Parallel Example: User Story 1

```bash
# Tests d'abord, fichiers distincts :
Tests/MediaHubCullingTests/LibraryPresentationModelTests.swift
Tests/MediaHubCullingTests/FilterBarLayoutTests.swift
Tests/MediaHubCullingTests/LibraryPresentationGridTests.swift

# Puis le code, dans l'ordre des dépendances :
Sources/MediaHubCulling/MediaHubCullingApp.swift
Sources/MediaHubCulling/FilterBar.swift
Sources/MediaHubCulling/PhotoGrid.swift
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 et phase 2.
2. US1 (T004 à T009).
3. Arrêter. Le sens du tri se vérifie sur la grille actuelle, sans liste.

### Incremental Delivery

1. Fondations : comparaison verrouillée contre le catalogue.
2. US1 : **Trier**, sélection, mémoire du sens.
3. US2 : **Affichage** et liste, mêmes gestes.
4. US3 : fenêtre minimale, vide, libellés, non-régression.
5. Une passe complète, puis l'essai manuel. Le commit suit la validation de la personne.

---

## Notes

- 18 tâches. US1 : 6. US2 : 4. US3 : 2. Fondations : 2. Polish : 3. Setup : 1.
- Le commit n'est pas une tâche intermédiaire. La constitution le réserve à la slice validée.
- Pas de mutation : aucun original, aucune transaction de catalogue.
