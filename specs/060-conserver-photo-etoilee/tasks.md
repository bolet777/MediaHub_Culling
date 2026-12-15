# Tasks: Conserver une photo étoilée

**Input**: Design documents from `/specs/060-conserver-photo-etoilee/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Règle et catalogue

- [x] T001 [US1] Ajouter `StarKeepRule`, `assignStars` et la restauration dans `Sources/CullingCore/StarKeep.swift` et `Sources/CullingCore/CatalogStarKeep.swift`
- [x] T002 [P] [US1] Tester les quatre états, le même nombre, l'échec de transaction et l'indépendance de `setRating` dans `Tests/CullingCoreTests/StarKeepCatalogTests.swift`
- [x] T003 [US3] Vérifier dans les mêmes tests que le retrait, `recordReadRatings` et l'ouverture de catalogue ne décident pas

## Phase 2: Geste

- [x] T004 [US1] Brancher `rate` sur `assignStars` sans `decide()` ni avance dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`
- [x] T005 [US2] Brancher `rateGroup`, étendre `PendingGroupUndo.rating` et restaurer notes et décisions ensemble
- [x] T006 [US1] Tester l'avance automatique, le retrait et le groupe mixte dans `Tests/MediaHubCullingTests/StarKeepModelTests.swift`

## Phase 3: Rattrapage

- [x] T007 [US4] Ajouter le décompte et l'écriture revérifiée dans `CatalogStarKeep.swift`
- [x] T008 [US4] Ajouter le menu, l'alerte et les libellés fr/en (`StarKeepCatchUp.swift`, `Localizable.xcstrings`)
- [x] T009 [US4] Tester le décompte, la revérification, la bibliothèque retirée et la seconde exécution

## Phase 4: Trace

- [x] T010 Noter la slice dans `specs/README.md`, `Tests/README.md` et `docs/README.md`, et l'essai manuel encore à faire dans `quickstart.md`
