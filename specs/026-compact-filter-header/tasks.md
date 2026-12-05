---
description: "Tâches de l’en-tête compact de la grille"
---

# Tasks: En-tête compact de la grille

**Input**: Design documents from `/specs/026-compact-filter-header/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Demandés par la spécification, le plan et quickstart.md. Les écrire d’abord ; ils échouent avant l’implémentation qu’ils décrivent.

**Organization**: Une phase par histoire. US1 est le parcours sans panneau. US2 ajoute le panneau. US3 rend les pastilles immédiates pendant qu’il est ouvert. US4 verrouille l’absence de tri et d’affichage. US5 couvre l’enregistrement.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier différent, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: US1…US5 dans les phases d’histoires seulement
- Chaque tâche nomme un fichier

## Path Conventions

Application existante : `Sources/MediaHubCulling/`, `Sources/CullingCore/`, `Tests/MediaHubCullingTests/`. Pas de nouveau paquet.

## Phase 1: Setup

**Purpose**: Garder la preuve visuelle d’avant et les fichiers hors périmètre.

- [X] T001 Capturer l’en-tête fermé sans filtre, à la fenêtre habituelle, avant toute modification d’interface, et l’enregistrer dans `specs/026-compact-filter-header/avant-en-tete.png`, comme le demande `specs/026-compact-filter-header/quickstart.md`

---

## Phase 2: Foundational

**Purpose**: Transitions pures entre critères appliqués et brouillon. Aucune histoire ne commence avant cette phase.

**⚠️ CRITICAL**: US2, US3 et US5 appellent ce type. L’interface ne l’écrit pas encore.

- [X] T002 Écrire les tests qui échouent des transitions de `specs/026-compact-filter-header/contracts/brouillon.md` dans `Tests/MediaHubCullingTests/FilterPanelSessionTests.swift` : ouvrir copie les quatre champs, éditer ne change pas les critères appliqués, appliquer les remplace et garde le nom, abandonner restaure la session absente, pastille et tout effacer écrivent l’effet puis terminent la session, la recherche termine la session sans effacer le nom, le dialogue tient la session, les trois issues du dialogue et les deux annulations de feuille suivent la table de `specs/026-compact-filter-header/data-model.md`
- [X] T003 Faire passer T002 avec `Sources/MediaHubCulling/FilterPanelSession.swift`, en citant `specs/026-compact-filter-header/data-model.md` : Critères appliqués.`decisions`, Critères appliqués.`stars`, Critères appliqués.`keyword`, Critères appliqués.`name`, Critères appliqués.`formats` ; Brouillon.`decisions`, Brouillon.`stars`, Brouillon.`keyword`, Brouillon.`formats` ; Session.`Absente`, Session.`Ouverte`, Session.`Tenue`. `name` ne fait pas partie du brouillon. Ne pas modifier `Sources/CullingCore/FilterCriteria.swift`

**Checkpoint**: Les transitions sont vraies sans fenêtre. L’application ne les montre pas encore.

---

## Phase 3: User Story 1 - Rechercher et parcourir dans un en-tête court (Priority: P1) 🎯 MVP

**Goal**: Nom, compteur, recherche immédiate et bouton « Filtres » sur deux lignes, sans rangée de pastilles vide et sans boutons Trier ni Affichage.

**Independent Test**: Bibliothèque sans critère. Le nom, le compteur, « Rechercher un fichier… » et « Filtres » sont là. La grille commence sous ce bloc, plus court que `avant-en-tete.png` à fenêtre égale. La frappe filtre tout de suite.

### Tests for User Story 1

- [X] T004 [P] [US1] Réécrire le cas fermé de `Tests/MediaHubCullingTests/FilterBarLayoutTests.swift` : à 1 020 × 640, `library-header` contient la recherche et « Filtres », pas de `filter-chip`, pas de `filters-clear-all`, pas de badge, pas de marqueur Trier ni Affichage, `decision-filter-button`, `star-filter-button`, `keyword-list-button` et `more-filters-button` absents de l’en-tête fermé, `fittingSize` toujours au plus 1 020 × 640
- [X] T005 [P] [US1] Dans `Tests/MediaHubCullingTests/FilterBarModelTests.swift`, vérifier que `setFilterSearchText` écrit tout de suite Critères appliqués.`name` (`specs/026-compact-filter-header/data-model.md`), que Entrée ou Échap garde ce texte, et qu’aucun brouillon n’existe

### Implementation for User Story 1

- [X] T006 [US1] Composer les deux lignes dans `Sources/MediaHubCulling/LibraryWindow.swift` et `Sources/MediaHubCulling/FilterBar.swift` : nom tronqué, compteur et messages d’état actuels seulement s’ils ont un texte, recherche extensible, bouton « Filtres ». Réutiliser `Theme` sans l’éditer (`Sources/MediaHubCulling/Theme.swift`). Aucun bouton Trier ni Affichage
- [X] T007 [US1] Retirer `FilterControls` de la pile de `Sources/MediaHubCulling/KeywordFilterBar.swift` tout en gardant les barres de collection, personne, période, note latérale, mot-clé ordinaire, l’avertissement IPTC et les membres introuvables
- [X] T008 [US1] Dans `Sources/MediaHubCulling/FilterBar.swift`, faire passer la recherche et « Filtres » à la ligne sous la largeur utile avec `FlowLayout`, sans chevauchement et sans agrandir la fenêtre minimale, puis faire passer T004

**Checkpoint**: US1 se regarde sans ouvrir le panneau. La recherche filtre comme avant.

---

## Phase 4: User Story 2 - Préparer des filtres puis les appliquer (Priority: P1)

**Goal**: Le panneau superposé montre le brouillon. Appliquer l’écrit. Fermer, Échap et le voile l’abandonnent. La grille ne bouge pas.

**Independent Test**: Avec un filtre déjà appliqué, changer un critère dans le panneau laisse les photos, les pastilles et le badge intacts. Appliquer les aligne. Fermer sans appliquer ne laisse rien à la réouverture. Le cadre de la grille est le même ouvert et fermé.

### Tests for User Story 2

- [X] T009 [P] [US2] Dans `Tests/MediaHubCullingTests/FilterBarLayoutTests.swift`, mesurer le cadre de la grille panneau fermé puis ouvert : même origine et même taille, à 1 020 × 640 et sur une fenêtre large. Le contenu du panneau plus haut que l’espace défile et reste dans la fenêtre
- [X] T010 [P] [US2] Réécrire dans `Tests/MediaHubCullingTests/KeywordLayoutTests.swift` les assertions qui exigent que la liste des mots-clés raccourcisse la grille. La nouvelle règle : ouvrir cette liste dans le panneau laisse le cadre de la grille inchangé et ne grandit pas `keyword-filter-bar`. Consigner dans le test que l’ancienne mesure est remplacée parce que la règle a changé
- [X] T011 [P] [US2] Réécrire dans `Tests/MediaHubCullingTests/ViewerLayoutTests.swift` l’attente de `keyword-list-button` dans l’en-tête. L’en-tête et `keyword-filter-bar` disparaissent toujours avec la vue agrandie, sans trou au retour. Ouvrir le panneau puis la vue ne vide pas la session ; au retour le panneau est de nouveau visible. La liste masquée n’augmente pas `fittingSize` au-delà de 640 pt

### Implementation for User Story 2

- [X] T012 [US2] Héberger la session dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : ouvrir copie Critères appliqués.`decisions`, `stars`, `keyword` et `formats` vers Brouillon.`decisions`, `stars`, `keyword` et `formats` (`specs/026-compact-filter-header/data-model.md`) ; éditer le brouillon ne publie pas `filters` ; appliquer écrit ces quatre champs et conserve Critères appliqués.`name` ; un échec de résolution du mot-clé n’écrit aucun des quatre et garde Session.`Ouverte` avec l’erreur non modale actuelle ; `requestGridFocus` ne vole pas le clavier en Session.`Ouverte` ni Session.`Tenue`
- [X] T013 [US2] Dessiner le panneau dans `Sources/MediaHubCulling/FilterBar.swift`, selon `specs/026-compact-filter-header/contracts/en-tete.md` : Décision, Étoiles, Mots-clés, Autres filtres repliée avec un format du brouillon visible sur le titre, « Appliquer » et « Fermer ». Les libellés « Toutes les décisions », « Toutes les notes » et « Tous les mots-clés » ne sont pas des valeurs de Brouillon
- [X] T014 [US2] Placer ce panneau dans `Sources/MediaHubCulling/LibraryWindow.swift` comme surface de la même fenêtre, ancrée sous « Filtres », au-dessus d’un voile qui couvre la grille et la barre latérale mais pas l’en-tête. Pas de popover système. Fermer, Échap quand le panneau est au premier plan, second clic sur « Filtres » et clic sur le voile appellent abandonner (Session.`Absente`, focus sur « Filtres »)
- [X] T015 [US2] Déplacer la liste des mots-clés dans la section du panneau (`Sources/MediaHubCulling/FilterBar.swift`, plus de liste inline dans `Sources/MediaHubCulling/KeywordFilterBar.swift`). Choisir une ligne écrit seulement Brouillon.`keyword`. La recherche de liste ne filtre pas la grille. Faire passer T010
- [X] T016 [US2] Dans `Sources/MediaHubCulling/FilterBar.swift` et `Sources/MediaHubCulling/MediaHubCullingApp.swift`, donner le focus au panneau à l’ouverture, le rendre à « Filtres » après abandon, et à la grille après appliquer. La vue agrandie et la comparaison masquent l’en-tête en passant la session à Session.`Tenue`, sans la vider. Faire passer T009 et T011

**Checkpoint**: Préparer, appliquer et abandonner fonctionnent. Les pastilles ne sont pas encore le geste testé panneau ouvert.

---

## Phase 5: User Story 3 - Lire et retirer les filtres appliqués (Priority: P1)

**Goal**: Pastilles et badge décrivent seulement les critères appliqués. Un clic sur une pastille ou « Tout effacer » agit même panneau ouvert, et ce retrait ne revient pas.

**Independent Test**: Plusieurs critères appliqués. Retirer une pastille pendant que le panneau contient d’autres modifications : la pastille part tout de suite, rouvrir et appliquer ne la ramène pas. « Tout effacer » vide la barre et laisse la vue courante.

### Tests for User Story 3

- [X] T017 [P] [US3] Dans `Tests/MediaHubCullingTests/FilterBarModelTests.swift`, avec une session ouverte et un brouillon différent : retirer une pastille, tout effacer, et saisir dans la recherche. Chaque geste écrit `filters`, passe en Session.`Absente`, et un appliquer ultérieur n’existe plus pour l’ancien brouillon. Le nom saisi reste. « Tout effacer » ne quitte pas la collection, la personne ni la période

### Implementation for User Story 3

- [X] T018 [US3] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, faire que `removeFilterChip`, `clearAllFilters` et l’entrée dans la recherche appliquent d’abord leur effet actuel sur Critères appliqués.`decisions`, `stars`, `keyword`, `name` et `formats`, puis terminent la session sans réécrire le brouillon (`specs/026-compact-filter-header/data-model.md`, geste « Retirer une pastille, Tout effacer » et « Utiliser la recherche »)
- [X] T019 [US3] Dans `Sources/MediaHubCulling/LibraryWindow.swift` et `Sources/MediaHubCulling/FilterBar.swift`, laisser les pastilles et « Tout effacer » au-dessus du voile pour qu’un seul clic les atteigne pendant que le panneau est ouvert
- [X] T020 [US3] Dans `Sources/MediaHubCulling/FilterBar.swift`, afficher le badge de « Filtres » comme le nombre de `filterChips` lus sur les critères appliqués, masqué à zéro, sans compter le brouillon ni les libellés d’absence
- [X] T021 [US3] Dans `Tests/MediaHubCullingTests/FilterBarLayoutTests.swift` et `Sources/MediaHubCulling/FilterBar.swift`, avec au moins dix pastilles et un titre long à 1 020 pt : les pastilles passent à la ligne, « Tout effacer » reste visible et cliquable, rien ne sort de la fenêtre

**Checkpoint**: Le badge, les pastilles et le résultat racontent la même combinaison appliquée.

---

## Phase 6: User Story 4 - Garder l’ordre et la densité actuels (Priority: P2)

**Goal**: Aucune commande de tri ni d’affichage. L’ordre et les colonnes restent ceux d’aujourd’hui.

**Independent Test**: À fenêtre égale, l’ordre des photos et le nombre de colonnes sont les mêmes qu’avant. Aucun menu Trier ou Affichage n’existe.

### Tests for User Story 4

- [X] T022 [US4] Dans `Tests/MediaHubCullingTests/FilterBarLayoutTests.swift`, affirmer l’absence de tout contrôle « Trier » et « Affichage ». Ne pas modifier `Sources/MediaHubCulling/PhotoGrid.swift` ni `Sources/CullingCore/FilterCriteria.swift` : l’ordre reste le chemin relatif et la densité reste `GridMetrics`

**Checkpoint**: US4 est vrai dès que l’en-tête de US1 ne contient pas ces boutons. Cette tâche empêche de les ajouter ensuite.

---

## Phase 7: User Story 5 - Enregistrer la combinaison comme collection intelligente (Priority: P2)

**Goal**: Les deux boutons ouvrent la même action. Brouillon identique : feuille actuelle. Brouillon différent : le dialogue à trois choix, sans abandon à l’ouverture. Annulations et succès suivent la spécification.

**Independent Test**: Combinaison enregistrable et brouillon identique : les deux boutons ouvrent la même feuille. Brouillon différent : le même dialogue. Après un succès, la collection est la vue et les pastilles sont vides.

### Tests for User Story 5

- [X] T023 [P] [US5] Étendre `Tests/MediaHubCullingTests/FilterPanelSessionTests.swift` : brouillon identique ou session absente ouvre la feuille sans dialogue ; brouillon différent ouvre le dialogue en Session.`Tenue` sans changer `filters` ; « Annuler » et Échap du dialogue réaffichent le même brouillon ; « Appliquer puis enregistrer » applique puis n’ouvre la feuille que si la combinaison reste enregistrable ; annuler cette feuille laisse les critères appliqués et Session.`Absente` ; « Enregistrer les critères appliqués » ouvre la feuille sur `filters` et garde le brouillon ; annuler cette feuille réaffiche le brouillon ; un succès termine la session pour que le brouillon ne recrée pas les pastilles
- [X] T024 [P] [US5] Dans `Tests/MediaHubCullingTests/FilterBarModelTests.swift`, jouer ces parcours sur `AppModel` : une seule surface à la fois entre le dialogue et `collectionDraft`, `canSaveCollection` lu sur les critères appliqués et jamais sur le brouillon, échec de mot-clé pendant « Appliquer puis enregistrer » sans feuille et sans écriture partielle, changement de bibliothèque qui ferme le dialogue et la session

### Implementation for User Story 5

- [X] T025 [US5] Ajouter la demande d’enregistrement dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : elle lit `combinationToSave` sur les critères appliqués (`specs/026-compact-filter-header/data-model.md`). Session absente ou brouillon identique appelle `beginSavingCollection()`. Brouillon différent passe en Session.`Tenue` et affiche le dialogue, sans appeler abandonner
- [X] T026 [US5] Présenter le dialogue dans `Sources/MediaHubCulling/CollectionSidebar.swift`, à côté de `CollectionDialogs`, jamais en même temps que `collectionDraft`. Texte exact : « Des modifications de filtres ne sont pas encore appliquées. Quels critères souhaitez-vous enregistrer ? » Choix : « Appliquer puis enregistrer », « Enregistrer les critères appliqués », « Annuler ». Échap et la fermeture du dialogue valent « Annuler »
- [X] T027 [US5] Brancher le bouton « Collection intelligente… » de l’en-tête et « Enregistrer comme collection intelligente… » du panneau, dans `Sources/MediaHubCulling/FilterBar.swift`, sur cette même demande. Le bouton d’en-tête garde le marqueur `save-smart-collection`, le libellé court et le nom accessible « Enregistrer comme collection intelligente… ». Les deux restent absents quand `canSaveCollection` est faux
- [X] T028 [US5] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, après « Appliquer puis enregistrer » puis annulation de la feuille, laisser les filtres appliqués. Après « Enregistrer les critères appliqués » puis annulation, rouvrir le panneau avec le brouillon. Sur le chemin de succès qui appelle `discardFilters`, terminer la session. Ouvrir la feuille ne doit pas être traité comme un clic sur le voile
- [X] T029 [US5] Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, faire que `resetFilterBar` et le changement de bibliothèque terminent la session et ferment le dialogue. Faire passer T023 et T024

**Checkpoint**: Les deux accès et les six issues (trois choix, deux annulations de feuille, succès) sont couverts.

---

## Phase 8: Polish

**Purpose**: Libellés, passes finales, essai visuel. Aucune mutation : le plan n’en demande pas, il n’y a ni transaction nouvelle ni écriture de fichier.

- [X] T030 [P] Vérifier les libellés accessibles du badge, des sections actives, du bouton d’enregistrement et du dialogue dans `Sources/MediaHubCulling/FilterBar.swift` et `Sources/MediaHubCulling/CollectionSidebar.swift` : l’état actif n’est pas porté par la seule couleur
- [X] T031 Lancer les tests ciblés `swift test --filter FilterPanelSessionTests`, `swift test --filter FilterBarModelTests`, `swift test --filter FilterBarLayoutTests`, `swift test --filter KeywordLayoutTests` et `swift test --filter ViewerLayoutTests`
- [X] T032 Lancer `swift build` une fois après T031
- [X] T033 Lancer `swift test` une fois après un T032 vert. Ne le relancer que si un échec ou une correction l’exige — **Fait avec une réserve** : 1 échec hors slice (`IndexingResponsivenessTests…`, `database is locked`), identique sur `HEAD` ; voir `verification.md`.
- [X] T034 Exécuter la liste visuelle de `specs/026-compact-filter-header/quickstart.md` avec `./Scripts/run-app.sh` et écrire dans `specs/026-compact-filter-header/verification.md` ce qui a été vu, par qui, et ce qui reste non fait. Joindre la capture d’après à côté de `specs/026-compact-filter-header/avant-en-tete.png` — **Fait par l'agent sur captures de la vraie fenêtre (fixture synthétique)** ; l'essai à la main avec `run-app.sh`, VoiceOver et l'image du dialogue ne sont pas faits ; voir `verification.md`.
- [X] T035 Vérifier qu’aucun diff ne touche `Sources/CullingCore/FilterCriteria.swift`, `Scripts/run-app.sh` ni `Scripts/install-app.sh`, et qu’aucun contrôle « Trier » ou « Affichage » n’a été ajouté

---

## Dependencies & Execution Order

### Phase Dependencies

- Setup (Phase 1) : tout de suite. T001 avant toute édition d’interface.
- Foundational (Phase 2) : après T001. Bloque toutes les histoires.
- US1 (Phase 3) : après la phase 2. Pas de dépendance envers US2–US5.
- US2 (Phase 4) : après US1, parce que le panneau s’ancre sur le bouton « Filtres » de l’en-tête.
- US3 (Phase 5) : après US2, parce que le clic pendant l’ouverture a besoin du voile et de la session hébergée.
- US4 (Phase 6) : après US1. Indépendante de US2, US3 et US5.
- US5 (Phase 7) : après US2 et US3, parce que les boutons, la session tenue et les pastilles immédiates doivent déjà exister.
- Polish (Phase 8) : après l’histoire que l’on décide de livrer. La passe complète attend US1 à US5.

### User Story Dependencies

- **US1 (P1)** : après la phase 2. MVP visuel et recherche.
- **US2 (P1)** : après US1. Première préparation de filtres réellement utilisable.
- **US3 (P1)** : après US2. Les transitions de pastille sont déjà testées sans fenêtre en phase 2 ; l’histoire branche le clic.
- **US4 (P2)** : après US1. Ne dépend pas du panneau.
- **US5 (P2)** : après US2. Le dialogue s’appuie sur la session tenue. US3 évite qu’une pastille retirée survive à un enregistrement lancé ensuite.

### Within Each User Story

- Tests d’abord, en échec, puis implémentation.
- Session pure avant le modèle, modèle avant les vues.
- Une histoire est démontrable à son checkpoint.

### Parallel Opportunities

- T004 et T005 ensemble.
- T009, T010 et T011 ensemble, après US1.
- T023 et T024 ensemble, après US3.
- T030 en parallèle du début de la phase 8, avant les passes longues.
- US4 peut avancer dès US1 terminée, pendant US2.

---

## Parallel Example: User Story 2

```bash
# Trois fichiers de tests, à écrire avant le panneau :
Task: "T009 cadre de grille stable dans Tests/MediaHubCullingTests/FilterBarLayoutTests.swift"
Task: "T010 nouvelle règle de liste dans Tests/MediaHubCullingTests/KeywordLayoutTests.swift"
Task: "T011 en-tête et session pendant la vue agrandie dans Tests/MediaHubCullingTests/ViewerLayoutTests.swift"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1, capture comprise.
2. Phase 2, transitions pures.
3. Phase 3, en-tête et recherche.
4. Arrêter et comparer la hauteur à `avant-en-tete.png`.
5. Le bouton « Filtres » est visible ; le panneau vient avec US2.

### Incremental Delivery

1. US1 : parcourir et chercher dans un en-tête court.
2. US2 : préparer, appliquer, abandonner, grille immobile.
3. US3 : pastilles et « Tout effacer » fiables panneau ouvert.
4. US4 : verrouiller l’absence de tri et d’affichage.
5. US5 : dialogue, feuille, annulations, succès.
6. Phase 8 : une compilation, une passe complète, l’essai visuel séparé des tests.

### Parallel Team Strategy

1. Phase 2 ensemble.
2. Ensuite une personne sur US1, puis US2 et US3 à la suite.
3. US4 peut partir dès la fin de US1.
4. US5 attend la session hébergée (fin de US2).

---

## Notes

- Ne pas committer. Ne rien installer dans `/Applications`.
- Ne pas modifier `Sources/CullingCore/FilterCriteria.swift`, `Scripts/run-app.sh`, `Scripts/install-app.sh`.
- Ne pas ajouter « Trier » ni « Affichage ».
- Les assertions de hauteur de liste dans `KeywordLayoutTests.swift` et de bouton Mots-clés dans `ViewerLayoutTests.swift` se réécrivent parce que la règle change. Les noter dans `verification.md`. Ne pas les affaiblir pour garder l’ancien comportement.
- Aucune tâche de mutation.
- Les essais de `quickstart.md` restent distincts de `swift test`.
