# Tasks: En-tête compact et plus soigné

**Input**: Design documents from `/specs/056-entete-compact-soigne/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/presentation.md, quickstart.md

**Tests**: demandés par la spécification (mise en page, langues, hauteur avant/après).

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

- [x] T001 Mesurer la hauteur d'union `library-header` ∪ `keyword-filter-bar` sur la scène capture (recherche faible, période, 1 280 × 800) avant modification, via `Tests/MediaHubCullingTests/HeaderCompactLayoutTests.swift`, et noter le nombre

## Phase 2: Foundational

- [x] T002 Créer `Sources/MediaHubCulling/ScopeBar.swift` : carte (`Theme.card`, bord `Theme.separator`), icône `accessibilityHidden`, texte une ligne tronqué au milieu, `ScopeExitButton` (flèche `arrow.right`, `QuietButtonStyle`, `fixedSize()` sur le bouton seulement). Champs contraints dans `data-model.md` (Bande de vue.Texte, Infobulle, Accessibilité, Sortie)

## Phase 3: User Story 1 — Une seule action « Tout effacer » (P1)

**Goal**: pastilles à gauche, coche devant « Analyse terminée », « Détails » | « Tout effacer » à droite, un seul bouton global.

**Independent Test**: recherche par contenu active : un marqueur `filters-clear-all`, aucun `content-search-clear` sur la rangée ; le bandeau `searchFailed` garde `content-search-clear`.

- [x] T003 [US1] Dans `Sources/MediaHubCulling/ContentSearchStatusLine.swift`, omettre le bouton `clearContentSearch` de la rangée nominale quand `FilterChips` affiche le bouton global ; le laisser dans `bannerActions` pour `.searchFailed`. Coche `checkmark` (`accessibilityHidden`) devant le segment `ContentSearchText.Analysis.finished` (`data-model.md` Rangée.Segment d'état)
- [x] T004 [US1] Dans `Sources/MediaHubCulling/FilterBar.swift`, aligner `FilterChips` : pastilles, texte d'état, espace, actions, filet 1 pt, `filters-clear-all` gris. Retirer le `.padding(.top, 5)` du bouton
- [x] T005 [US1] Étendre `Tests/MediaHubCullingTests/HeaderCompactLayoutTests.swift` : un seul `filters-clear-all`, `content-search-clear` absent de la rangée nominale et présent pour un échec de recherche ; anglais (`AppLanguage.apply(.en)`) sans débordement de « Clear all »

## Phase 4: User Story 2 — Carte « aucune correspondance » (P1)

**Goal**: carte arrondie, loupe, titre, sous-titre, pastille ; le bouton passe sous le texte en largeur étroite.

**Independent Test**: titre, sous-titre et bouton présents ; à largeur étroite le bouton est sous le texte ; pas de débordement en français ni en anglais.

- [x] T006 [US2] Remplacer `weakMatchBanner` dans `Sources/MediaHubCulling/ContentSearchStatusLine.swift` par la carte `ViewThatFits` de `contracts/presentation.md` (loupe, filet, titre gras, sous-titre gris, pastille). Garder les marqueurs `content-search-weak-banner` et `content-search-show-despite`. Aucun `.fixedSize(horizontal: false, vertical: true)`
- [x] T007 [US2] Dans `Tests/MediaHubCullingTests/HeaderCompactLayoutTests.swift`, vérifier titre, sous-titre, bouton, passage du bouton sous le texte à largeur étroite, et « Show anyway » en anglais. Si `testV04721` (plafond 56 pt) ne tient plus, adapter l'assertion dans `Tests/MediaHubCullingTests/ContentSearchStatusLineLayoutTests.swift` en gardant l'intention

## Phase 5: User Story 3 — Bandes de vue (P1)

**Goal**: période, collection, collection manuelle, personne, note et mot-clé partagent `ScopeBar` ; flèche à la place de la croix ; textes et accessibilité inchangés.

**Independent Test**: texte de période inchangé, bouton avec flèche, pas de débordement de 340 à 1 000 pt en français et en anglais. Marqueurs `note-filter-bar` et `note-filter-clear` toujours là. Taille minimale de fenêtre inchangée.

- [x] T008 [P] [US3] Brancher `PeriodBar` dans `Sources/MediaHubCulling/PeriodTree.swift` sur `ScopeBar` (icône `folder`, `data-model.md` Bande de vue)
- [x] T009 [P] [US3] Brancher la barre de collection et la barre de mot-clé dans `Sources/MediaHubCulling/KeywordFilterBar.swift` (`square.stack`, `tag`)
- [x] T010 [P] [US3] Brancher `PersonBar` dans `Sources/MediaHubCulling/PeopleSection.swift` (icône `person`)
- [x] T011 [P] [US3] Brancher `ManualCollectionBar` dans `Sources/MediaHubCulling/ManualCollectionSection.swift` (icône `folder`) en gardant le bouton retirer la photo
- [x] T012 [P] [US3] Brancher `NoteFilterBar` dans `Sources/MediaHubCulling/NoteFilterSection.swift` (icône `star`) en gardant `note-filter-bar` et `note-filter-clear`
- [x] T013 [US3] Dans `Tests/MediaHubCullingTests/HeaderCompactLayoutTests.swift`, barre de période de 340 à 1 000 pt, français et anglais (« Whole library »), texte inchangé, flèche présente, pas de débordement

## Phase 6: User Story 4 — En-tête plus court (P2)

**Goal**: plus de vide entre le champ et les pastilles ; espacement vertical 8 pt ; hauteur d'union strictement inférieure.

**Independent Test**: la hauteur mesurée après est inférieure à T001 ; l'écart champ → pastilles n'est plus un grand vide ; la fenêtre minimale ne grandit pas.

- [x] T014 [US4] Resserrer les marges dans `Sources/MediaHubCulling/LibraryWindow.swift` (bas d'en-tête) et `Sources/MediaHubCulling/KeywordFilterBar.swift` (bas de barre) sans descendre le `spacing` de l'en-tête sous 8 pt, et sans vue vide entre le champ et les pastilles
- [x] T015 [US4] Remesurer dans `Tests/MediaHubCullingTests/HeaderCompactLayoutTests.swift` et écrire les deux hauteurs dans `specs/056-entete-compact-soigne/verification.md`. Assertion : hauteur stricte inférieure

## Phase 7: Polish

- [x] T016 Adapter les assertions de mise en page dont la position change (intention conservée) dans les suites nommées par la spec : `ContentSearchLayoutTests`, `ContentSearchHeaderLayoutTests`, `ContentSearchStatusLineLayoutTests`, `FilterBarLayoutTests`, `PeriodLayoutTests`, `CollectionLayoutTests`, `PeopleLayoutTests`, `KeywordLayoutTests`, `ManualCollectionLayoutTests`, `NoteCompactLayoutTests`, `HeaderSnapshotTests`
- [x] T017 Lancer `./Scripts/test.sh fast` puis `./Scripts/test.sh full` et consigner le résultat dans `specs/056-entete-compact-soigne/verification.md`, avec la liste d'essais manuels de `quickstart.md`

## Dependencies

- T001 avant toute modification d'interface (la mesure « avant »)
- T002 avant T008–T012
- T003 avant T004
- T006 avant T007
- T014 après T004 et T006 (les marges se jugent sur la présentation finale)
- T015 après T014
- T016–T017 en dernier

Ordre des histoires : US1 et US2 peuvent se suivre dans `ContentSearchStatusLine.swift` (même fichier). US3 dépend de T002 et peut suivre. US4 en dernier pour mesurer le résultat assemblé.

## Parallel

- T008, T009, T010, T011, T012 touchent des fichiers distincts une fois T002 écrit.

## MVP

US1 (T003–T005) suffit pour retirer le double « Tout effacer ». La slice n'est livrée qu'avec US2, US3 et US4, comme demandé.

## Implementation strategy

Mesurer, puis le composant partagé, puis la rangée, la carte, les bandes, les marges, les tests, les deux passes.
