---
description: "Task list for the year-month-navigation slice"
---

# Tasks: Navigation par années et mois

**Input**: Design documents from `/specs/007-year-month-navigation/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/periodes-barre-laterale.md, contracts/vue-exclusive.md, quickstart.md

**Tests**: Demandés par la spec : règles de forme, classement et sommes (jeux fixes et aléatoires), vue exacte et nombres égaux, sélection et aperçu, retour, exclusivité (huit transitions), absence d'écriture et de disque, actualisation, volume absent, relancement, grille et clavier, disposition, démonstration.

**Organization**: Tâches groupées par user story, **après une préparation (T001, T002) et des fondations (T003 à T009)** qui comprennent la **mise en commun de la logique de vue**, faite **avant** la période et sous tests de caractérisation. Pas de branche Git, pas d'intégration continue. **Commit** : un commit local dédié à la slice, créé **après** sa validation manuelle par l'utilisateur ; aucun push.

**Statut** : **slice close le 2026-12-02 : T001 à T031 faites.** Périmètre validé par l'utilisateur le 2026-12-02 (ordre des années décroissant, années `0001` à `9999`) ; 694 tests automatisés verts (`verification.md`) ; **les cinq contrôles manuels ont été réalisés et déclarés réussis par l'utilisateur le 2026-12-02** (section 5 de `verification.md`, sans détail supplémentaire) ; commit local dédié, aucun push.

**Périmètre rappelé** : arbre repliable sous la bibliothèque affichée ; années de la plus récente à la plus ancienne, mois croissants (décision de l'utilisateur) ; années reconnues de `0001` à `9999` ; **l'utilisateur sélectionne le dossier parent qui contient les années**, l'année n'est jamais déduite du nom de la racine ; « Sans mois » et « Hors structure » ; nombres qui s'additionnent ; vue exclusive d'une période ; retour simple ; période de **dossier**, jamais date de prise de vue ; aucune table, aucune migration, aucun fichier lu ni écrit ; une seule logique de choix de vue ; aucune refonte d'identité, aucun rapprochement automatique.

**Limites déclarées** : l'arbre de la bibliothèque **affichée** seulement ; règle stricte `AAAA/MM` en tête de chemin (un dossier choisi au niveau d'une année est « hors structure ») ; dossiers vides sans ligne ; période non conservée au relancement ; pas de combinaison de critères ; performance **non promise** (mesure T006).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: user story concernée
- Chaque tâche cite un chemin de fichier ; une tâche qui implémente un champ contraint cite `data-model.md` et son `Entité.champ`

## Phase 1: Préparation (aucun code de production)

**Purpose**: données de test et **filet de sécurité** avant de toucher à la logique de vue.

- [X] T001 [P] Écrire `Tests/Support/PeriodLibraryFixtures.swift` : la liste de fichiers de `research.md`, section 11 (29 photos, un dossier vide, des fichiers non pris en charge), les nombres attendus (`2022 = 2`, `2023 = 11`, `2024 = 11`, hors structure `= 3`) et les quatre ajouts d'actualisation (`2024/04` ×2, `2025/01`, `2024/03/nouvelle.jpg` ; attendus : 2024 `= 14`, 2025 `= 1`, total `= 33`). Images minuscules générées par `TemporaryLibrary` ; **aucune vraie image**.
- [X] T002 Écrire `Tests/MediaHubCullingTests/ScopeTransitionTests.swift` : **tests de caractérisation du code actuel**, sans toucher à la production. Matrice des quatre vues existantes (filtre, collection intelligente, collection manuelle, personne) : chaque transition « A → B » (grille, nombres, barre, sélection conservée ou vidée, état exclusif, observation de A sans effet après la sortie) et chaque sortie (`clearKeywordFilter`, `leaveCollection`, `leavePerson`) ; échec de préparation sans effet ; changement de bibliothèque. **Ils doivent passer au vert sur le code actuel, sans le modifier** (contrat `vue-exclusive.md`, I1 à I7 pour les quatre vues). **Aucune tâche de production ne commence avant leur passage au vert.**

**Checkpoint** : `swift test --filter ScopeTransitionTests` vert sur le code inchangé. Sinon, le test (pas le code) est faux : le corriger, ne pas « réparer » la production.

---

## Phase 2: Foundational (règles, index, mise en commun de la logique de vue)

**Purpose**: tout ce dont les quatre stories dépendent, sans interface.

### Tests (d'abord ; ils échouent avant l'implémentation)

- [X] T003 [P] Écrire `Tests/CullingCoreTests/FolderPeriodRulesTests.swift` : année (quatre chiffres ASCII, `0001` à `9999`, **sans borne historique** : `0001`, `1080`, `1825`, `2160`, `2100`, `9999` reconnus ; `0000`, `10000`, `2024 `, `２０２４` pleine chasse et `٢٠٢٤` refusés), mois (deux chiffres ASCII, 01 à 12 ; `3`, `00`, `13`, `03-Vacances` refusés), le **fichier n'est jamais un segment**, chemin à la racine, segments vides, accents décomposés dans un sous-dossier : chaque ligne de la table de `research.md`, section 2.
- [X] T004 [P] Écrire `Tests/CullingCoreTests/PeriodIndexTests.swift` : les nombres de SC-001 sur la fixture de T001 ; les **invariants 1 à 7** de `data-model.md` sur la fixture **et** sur des listes de chemins tirées au hasard avec **graine fixe** ; années **décroissantes** (la plus récente d'abord), mois croissants ; aucune ligne à zéro ; `hasRecognizedYear` faux pour une bibliothèque sans année ; filtre par `PeriodSelection` (année = mois + sans mois, mois, sans mois, hors structure) **dans l'ordre de la liste** ; migrations `v1` à `v6` identiques et **aucune table de plus** (comme les tests de schéma de la 005 et de la 006).

### Implementation

- [X] T005 Écrire `Sources/CullingCore/FolderPeriod.swift` (pur, sans GRDB, sans Foundation fichier) : `PeriodRules` (`yearRange`, `parseYear`, `parseMonth`, `placement(ofRelativePath:)`, cf. `data-model.md` `PeriodRules.yearRange`, `PeriodRules.parseYear`, `PeriodRules.parseMonth`), `Placement` (`Placement.month`, `Placement.yearOnly`, `Placement.outside`), `PeriodSelection`, `PeriodIndex.build(from:)` (`PeriodIndex.placements`, `PeriodIndex.years`, `PeriodIndex.outsideCount`, `PeriodIndex.total`, `PeriodIndex.hasRecognizedYear`, `YearNode.count`, `MonthNode.count`). **Une seule** fonction de tri des années. T003 et T004 passent.
- [X] T006 [P] **Mesure** (aucune assertion de temps dans la suite) : `Tests/CullingCoreTests/PeriodIndexMeasureTests.swift`, 50 000 puis 100 000 chemins synthétiques en mémoire (`ContinuousClock`), temps de `PeriodIndex.build` et du filtre d'une période ; les durées sont **affichées** et consignées dans `verification.md`. Le test n'asserte que la **justesse** (sommes). Si la construction dépasse environ 100 ms : consigner, et décider du repli de `research.md`, section 9 **avant** T012 (calcul hors du thread principal d'abord).
- [X] T007 Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : introduire `ViewScope` et `replaceScope(with:)` (contrat `vue-exclusive.md`, section 2 : annuler les observations, remettre à zéro **tout** l'état de vue, installer, recalculer **une fois**, rendre le clavier à la grille) ; faire passer par elle `applyFilter`, `selectManualCollection`, `selectPerson`, `leaveActiveScope`, `clearKeywordFilter`, `leaveCollection` et `leavePerson`, **sans changer leur nom, leur signature ni leur comportement** ; la préparation qui peut échouer reste **avant** l'appel ; les observations s'installent **après**. Vérifier à la main le piège du retour anticipé de `clearKeywordFilter()`.
- [X] T008 Dans `MediaHubCullingApp.swift` : `recomputeDisplayedPhotos()` devient **un `switch`** sur la vue active (`contracts/vue-exclusive.md`, section 3) ; `resetKeywordFilterState()` et `resetCollectionState()` utilisent la même remise à zéro (changement de bibliothèque : I5).
- [X] T009 **Checkpoint de la mise en commun** : `swift test` complet. **Toutes** les assertions existantes passent **sans modification** : `git diff --stat -- Tests/` ne montre que des fichiers **ajoutés** (SC-007). Si un test existant doit changer : **s'arrêter**, consigner la raison dans `verification.md`, la présenter à l'utilisateur.

**Checkpoint** : règles pures et index verts ; mise en commun faite, suite complète verte, aucune assertion existante modifiée ; mesure consignée.

---

## Phase 3: User Story 1 - Parcourir par année et par mois (Priority: P1) 🎯 MVP

**Goal**: l'arbre sous la bibliothèque, la vue d'une année ou d'un mois, la barre, le retour.

**Independent Test**: fixture de T001 : arbre `2022 (2)`, `2023 (11)`, `2024 (11)` ; « Mars » (2024) = 8 photos dont les sous-dossiers profonds ; « 2024 » = 11 ; ligne = barre = grille ; « Toute la bibliothèque » = 29, sélection conservée.

### Tests for User Story 1

- [X] T010 [P] [US1] Écrire `Tests/MediaHubCullingTests/PeriodModelTests.swift` (modèle réel, vrai indexeur, bibliothèque temporaire) : arbre et nombres ; ordre ; **chaque ligne** : ligne = barre = grille et contenu exact, dans l'ordre de la bibliothèque ; sous-dossiers profonds ; année = mois + sans mois ; sélection conservée si présente, **vidée sinon avec l'aperçu**, jamais déplacée ; même période : aucun effet, aucun saut de focus ; sortie par le bouton et par la ligne de la bibliothèque (le simple filtre n'est **pas** touché par ce clic) ; sélection conservée à la sortie ; changement de bibliothèque : période et arbre remis à zéro ; **aucune écriture dans le catalogue et aucun fichier ouvert** par construire, déplier, choisir, quitter (I8, empreinte du dossier) ; libellés d'accessibilité ; aucune occurrence de « prise le » ni « daté » dans les textes.
- [X] T011 [P] [US1] Écrire `Tests/MediaHubCullingTests/PeriodGridTests.swift` (fenêtre hors écran, comme `PeopleGridTests`) : la grille d'une période dans l'ordre de la bibliothèque ; flèches ; `P` `R` `X` `U` ; avance automatique ; décision visible dans la période ; une photo décidée reste décidée après sortie.

### Implementation for User Story 1

- [X] T012 [US1] Dans `MediaHubCullingApp.swift` : `periodIndex` reconstruit dans l'observation de `photos` (selon la décision de T006) ; `activePeriod` ; `selectPeriod(_:)` (sans effet si déjà affichée ; sinon `replaceScope`, **sans requête ni observation**) ; `leavePeriod()` ; `leaveCollection()` quitte aussi la période ; `expandedYears`, `isPeriodTreeCollapsed`, `toggleYear(_:)`, `togglePeriodTree()` ; l'année de la période affichée est dépliée d'office ; remise à zéro au changement de bibliothèque ; `displayedPhotos` de la période par `periodIndex.placements`.
- [X] T013 [P] [US1] Écrire `Sources/MediaHubCulling/PeriodTree.swift` : `PeriodText` (libellés des mois, barre, infobulles, libellés d'accessibilité, annonces ; **purs**) et les lignes de l'arbre (année avec chevron séparé, mois, bas de liste) ; aucun `.fixedSize(horizontal: false, vertical: true)` ; tronquer au milieu, nombre jamais poussé hors de la barre.
- [X] T014 [US1] Dans `Sources/MediaHubCulling/LibraryWindow.swift` : l'arbre **immédiatement sous la ligne de la bibliothèque affichée** (chevron à gauche, zone distincte) ; surbrillance : la période affichée, **pas** la ligne de la bibliothèque ; clic sur la ligne de la bibliothèque déjà affichée : `leaveCollection()` (qui quitte aussi la période). Dans `Sources/MediaHubCulling/KeywordFilterBar.swift` : la branche « Période » de la barre (texte, bouton « Toute la bibliothèque », infobulle, annonce).
- [X] T015 [US1] Clavier et focus : `requestGridFocus()` une fois par changement de vue ; un simple dépliage ne déplace pas le focus ; vérifier avec T010 et T011.

**Checkpoint**: US1 essayable seule (jalon avant les stories suivantes) : tests T010 et T011 verts.

---

## Phase 4: User Story 2 - Aucune photo cachée, même hors structure (Priority: P2)

**Goal**: « Sans mois » et « Hors structure » ; nombres qui s'additionnent ; pas d'arbre sans année reconnue.

**Independent Test**: fixture de T001 : « Sans mois » 2023 = 2, 2024 = 2 ; « Hors structure » = 3 ; somme 29 = en-tête ; bibliothèque plate : aucun arbre.

- [X] T016 [P] [US2] Compléter `PeriodModelTests.swift` : « Sans mois » et « Hors structure » se choisissent comme une période (vue, barre, nombres) ; somme des lignes = en-tête, partout ; **aucune ligne** pour un dossier vide ni pour des fichiers non pris en charge ; bibliothèque sans année reconnue : aucun arbre, rien d'autre ne change ; bibliothèque choisie au niveau d'une année : tout « hors structure », aucun arbre ; photo illisible ou indisponible : comptée.
- [X] T017 [US2] Dans `PeriodTree.swift` et `LibraryWindow.swift` : ligne « Sans mois » (indentation des mois, après eux) et « Hors structure » (après la dernière année) ; infobulles de la barre pour ces deux cas ; arbre absent quand `hasRecognizedYear` est faux (FR-008).

**Checkpoint**: US1 et US2 verts ; aucune photo n'échappe à l'arbre.

---

## Phase 5: User Story 3 - Suivre les changements du dossier et du volume (Priority: P3)

**Goal**: arbre juste après actualisation ; navigation d'après le catalogue ; relancement.

**Independent Test**: après les quatre ajouts de T001 et une actualisation : 2024 = 14 (Mars 9, Avril 2, Novembre 1, Sans mois 2), 2025 = 1, total 33 ; dossier déplacé : les clics répondent encore.

- [X] T018 [P] [US3] Écrire `Tests/MediaHubCullingTests/PeriodRefreshModelTests.swift` (dossier temporaire, vrai indexeur, vraie découverte) : nouveau mois **entre** deux mois, nouvelle année, fichier ajouté (SC-006) ; mois entier disparu : sa ligne disparaît ; **période affichée devenue vide** : la vue reste, message « Aucune photo dans cette période. », sortie ; état déplié conservé, année disparue oubliée ; sélection selon la règle ; nombres provisoires « … » pendant la découverte, absents après.
- [X] T019 [P] [US3] Dans le même fichier : **dossier de la bibliothèque déplacé après la découverte** (bibliothèque `missing`) et dossier rendu inaccessible : l'arbre et les vues répondent aux mêmes nombres, aucune photo retirée, aucun accès disque au clic (SC-004), infobulle « D'après le catalogue » ; **relancement** (nouveau modèle sur le même catalogue) : vue entière, arbre replié, aucun fichier relu pour l'arbre, décisions, collections et appartenances intactes.
- [X] T020 [US3] Compléter `AppModel` et `PeriodTree.swift` pour ce que T018 et T019 révèlent (oubli des années disparues dans `expandedYears`, mention du catalogue, vue qui ne se ferme jamais seule : I6). Aucune écriture, aucun nouveau cas dans `Catalog`.

**Checkpoint**: US1 à US3 verts.

---

## Phase 6: User Story 4 - Une seule vue à la fois, sans rien perdre (Priority: P4)

**Goal**: la période cohabite avec les quatre autres vues sans combinaison ; rien n'est modifié par la navigation.

**Independent Test**: les huit transitions période ↔ {filtre, collection intelligente, collection manuelle, personne} ne laissent qu'une vue ; décisions et appartenances inchangées.

- [X] T021 [P] [US4] Compléter la caractérisation avec la période, **dans un fichier séparé `ScopeTransitionPeriodTests.swift`** (pour que `ScopeTransitionTests.swift`, passé avant le refactor, reste intact) : **huit transitions**, grille, nombres, barre, sélection, observations tardives sans effet (I1 à I7 pour cinq vues) ; décisions, appartenances, mots-clés et personnes **identiques** avant et après une série de navigations (comparaison d'empreintes de table) ; une décision posée dans la période est celle de la photo ailleurs.
- [X] T022 [US4] Corriger ce que T021 révèle ; **vérifier que les tests des slices 001 à 006 passent sans modification** (SC-007) : `swift test` complet, `git diff --stat -- Tests/` n'ajoute que des fichiers.

**Checkpoint**: les quatre stories vertes.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T023 [P] Écrire `Tests/MediaHubCullingTests/PeriodLayoutTests.swift` (vraie `LibraryWindow` hors écran) : quarante années dépliées et repliées ; largeur minimale ; « Septembre », « Sans mois », « Hors structure » sans troncature fautive ; chevron et texte à zones distinctes ; surbrillance (période, jamais deux lignes) ; bibliothèque `missing` avec arbre ; **trois colonnes et taille minimale inchangées**.
- [X] T024 [P] Écrire `Tests/CullingMediaTests/PeriodFixtureExportTests.swift` (sauté sans `CULLING_EXPORT_YEARS` / `CULLING_YEARS_REFRESH`) et `Tests/CullingMediaTests/PeriodDemoFixturesTests.swift` : la démonstration écrit les 29 photos ; le changement **d'actualisation** n'**ajoute** que quatre fichiers, **une seule fois**, **sans rien supprimer ni déplacer** ; refus **avant d'écrire** d'un dossier sans marqueur, d'un autre marqueur, vide, ordinaire, d'un lien symbolique, hors des répertoires temporaires.
- [X] T025 Modifier `Scripts/demo-library.sh` : `--years [dossier]` (défaut `/tmp/culling-demo-years`) et `--years-refresh [dossier]` ; mêmes garde-fous que `--people` (marqueur `.culling-demo-fixtures`, dossier temporaire, refus d'un dossier non vide ou d'un lien symbolique) ; **aucun `rm`, aucun `mv`** ; messages : ce qu'il faut voir (29 ; 33 après actualisation).
- [X] T026 **Mutations** : seize modifications ciblées sur des **copies** (M01 borne haute `9999` → `2099`, M02 borne basse `1` → `1826`, M03 mois à un chiffre accepté, M04 mois `13` accepté, M05 le fichier compte comme segment, M06 « Sans mois » absent du compte de l'année, M07 « Hors structure » masqué, M08 ordre des années croissant, M09 la sélection passe à la première photo au changement de période, M10 `selectPeriod` conserve le filtre (non exclusif), M11 `selectPeriod` énumère le disque, M12 la période vide se ferme toute seule, M13 la ligne de la bibliothèque ne quitte pas la période, M14 `expandedYears` remis à zéro à l'actualisation, M15 chiffres non ASCII acceptés, M16 suffixe « … » absent) ; chacune doit faire échouer **au moins un** test ; **contrôle de restauration des sources par SHA-256** ; résultat consigné dans `verification.md`. Une mutation non détectée : ajouter le test, pas relâcher la mutation.
- [X] T027 Documents : `Tests/README.md` (une ligne par fichier de test, état et nombre de tests), `README.md` (état de la slice **sans** la dire clôturée), `docs/README.md` (état), `specs/README.md` (ligne 7), `verification.md` (distinguer **tests**, **mesure T006**, **mutations**, **essais manuels de l'utilisateur**). **Ne pas** consigner d'écart dans `docs/02-architecture.md` avant la validation de l'utilisateur.
- [X] T028 `swift test` complet et `swift build` ; reconstruire la **copie isolée** (`Scripts/run-app.sh` ne remplace rien dans `/Applications`) **sans la lancer** ; vérifier que la copie correspond au code courant. Aucun dossier ni catalogue réel n'est touché ; aucune touche système synthétique.
- [X] T029 **POINT D'ARRÊT : présenter à l'utilisateur** le bilan (fonctions, limites, dernier `swift test`, mesure T006, mutations), les **commandes de démonstration** exactes et la **checklist de cinq contrôles** (`quickstart.md`) ; **attendre sa validation**. Ne pas commencer la slice suivante.
- [X] T030 **Faite par l'utilisateur** : les cinq contrôles de `quickstart.md`. Ses résultats sont consignés **comme les siens** dans `verification.md`, à part des tests.
- [X] T031 Clôture, **seulement après T030** : statuts de `spec.md`, `quickstart.md`, `plan.md`, `tasks.md`, `specs/README.md`, `README.md`, `docs/README.md` ; consigner dans `docs/02-architecture.md` l'écart « arbre de la bibliothèque affichée » (`research.md`, section 4) ; inspecter le diff ; **commit local dédié** (aucun build, cache, catalogue ni donnée personnelle) ; **aucun push**.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Préparation (T001, T002)** : d'abord ; T002 **vert sur le code actuel** avant tout code de production.
- **Fondations (T003 à T009)** : après la préparation ; **bloquent toutes les stories**. T007 → T008 → T009 dans l'ordre ; T005 avant T006.
- **US1 (T010 à T015)** : après T009 et T005.
- **US2** : après T012 à T014. **US3** : après T012 ; indépendante de US2. **US4** : après T012.
- **Polish (T023 à T031)** : après les stories voulues ; T029 avant T030 ; T031 après T030.

### User Story Dependencies

- **US1** : aucune autre story ; **MVP**.
- **US2** : étend l'arbre de l'US1 (deux lignes, une règle).
- **US3** : s'appuie sur l'arbre et la vue de l'US1.
- **US4** : s'appuie sur la période de l'US1 et sur les tests de T002.

### Within Each User Story

- Tests écrits **d'abord** et vus échouer ; puis l'implémentation ; puis le point de contrôle.
- La mise en commun (T007 à T009) **ne se mélange pas** avec l'ajout de la période : deux étapes, deux contrôles.

### Parallel Opportunities

- T001 et T002 (fichiers distincts, mais T002 ne dépend pas de T001) ; T003 et T004 ; T006 après T005 ; T010 et T011 ; T013 et T012 (fichiers distincts) ; T018 et T019 (même fichier : à séquencer) ; T023 et T024.

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Préparation (T001, T002) → vert sur le code actuel.
2. Fondations (T003 à T009) → suite complète verte, assertions inchangées.
3. US1 (T010 à T015) → arbre, vue, retour : **jalon essayable**.
4. Montrer à l'utilisateur **avant** les stories suivantes si la charge l'exige.

### Incremental Delivery

US1 → US2 (aucune photo cachée) → US3 (actualisation, volume, relancement) → US4 (cohabitation) → polish, démonstration, mutations → point d'arrêt (T029).

### Coupes possibles (si la mesure ou la charge l'exigent)

- Mesure T006 défavorable : repli de `research.md`, section 9, sans changer le contrat visible.
- La mise en commun (T007 à T009) trop coûteuse : **ne pas copier** la remise à zéro une cinquième fois sans le dire ; en parler à l'utilisateur (c'est la demande explicite de la slice).
- Disposition (T023) : l'infobulle de section et les libellés d'accessibilité peuvent être réduits, **pas** les règles de troncature.

---

## Notes

- Aucune bibliothèque réelle, image, sidecar, catalogue digiKam ou application installée n'est touché. Toutes les données sont temporaires.
- Aucune touche système synthétique, aucune installation dans `/Applications`, aucun commit ni push avant la validation de l'utilisateur.
- Chaque tâche qui touche un test existant l'écrit dans `verification.md` avec sa raison (SC-007).
- Les formes réelles de dossiers de l'utilisateur ne sont **pas** connues ; la règle stricte est la plus simple, et un seul fichier la porte.
