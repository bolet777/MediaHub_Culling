---
description: "Tâches des repères de décision et de sélection"
---

# Tasks: Repères de décision et sélection

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [quickstart.md](quickstart.md)

**Prerequisites**: plan.md, spec.md. Pas d’implémentation dans cette liste : les cases restent ouvertes.

**Tests**: demandés par la spécification (FR-017, SC-008). Les écrire pour qu’ils échouent avant le code qu’ils couvrent.

**Organization**: une phase par histoire. US2, US3 et US5 modifient `PhotoGrid.swift` après US1 : les enchaîner sur ce fichier. Pas de commit tant que la personne n’a pas validé la slice dans la vraie fenêtre. Pas d’installation, pas de push.

**Révision du 2026-12-07** : l’opacité du voile est `0.50`, la petite croix rejetée est `#E09A88` sur `#4A342F`, puis un grand X bronze incrusté (`#5C4034` à `0.50`, une seule silhouette) remplace le double trait terracotta. Les cases déjà cochées décrivent la première livraison (`0.80`, `#C98478` / `#5A423D`, sans grand X). Le contrat et le modèle font foi.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

**Purpose**: Isoler la palette avant les vues.

- [X] T001 Créer `Sources/MediaHubCulling/DecisionMarkStyle.swift` avec les constantes de [research.md](research.md) section 2 et l’opacité `0.80`, sans vue. Les champs contraints sont `DecisionMark.glyph`, `DecisionMark.disc` et `PhotoVeil.opacity` dans [data-model.md](data-model.md).

---

## Phase 2: Foundational

**Purpose**: Une seule définition, branchée sur le thème. Bloque les histoires.

**Checkpoint**: les tests de style passent ; les disques saturés ne sont plus la source.

- [X] T002 Écrire `Tests/MediaHubCullingTests/DecisionMarkStyleTests.swift` : inégalités conserver plus vert, à revoir plus chaud, rejeter plus rouge ; disque différent du glyphe ; `PhotoVeil.opacity` vaut `0.80` et reste dans l’intervalle documenté ; `SelectionChrome.borderColor` est le cuivre et n’est aucune couleur de `DecisionMark.glyph` ; `DecisionMark.decision` `none` n’a ni symbole ni disque ([data-model.md](data-model.md)).
- [X] T003 Faire déléguer `Theme.nsDecisionDisc` et `Theme.nsDecisionTint` à `DecisionMarkStyle` dans `Sources/MediaHubCulling/Theme.swift`, pour que `testRejectStaysACrossAndTheStarsAreNotAScore` dans `Tests/MediaHubCullingTests/DecisionPresentationTests.swift` reste vrai sans être affaibli.

---

## Phase 3: User Story 1 - Lire la décision sous les étoiles (Priority: P1)

**Goal**: Coche, horloge et croix bronze discrètes, grille et liste, sous les étoiles. Le grand X centré est la révision du 2026-12-07, décrite par le contrat, pas par les cases de cette phase.

**Independent Test**: Quatre photos, grille puis liste. Sans décision n’a pas d’icône. Les symboles restent `checkmark`, `clock`, `xmark`.

### Tests

- [X] T004 [P] [US1] Écrire `Tests/MediaHubCullingTests/DecisionMarkGridTests.swift` : les trois symboles et les libellés « Décision : Conservée », « Décision : À revoir », « Décision : Rejetée » en grille et en liste ; `DecisionMark.hidden` quand `DecisionMark.decision` est `none` ; aucun symbole `trash` ; le cadre de la photo ne porte pas l’icône de décision ([data-model.md](data-model.md), [contracts/reperes.md](contracts/reperes.md)).

### Implementation

- [X] T005 [US1] Dessiner dans `DecisionMarkView` de `Sources/MediaHubCulling/PhotoGrid.swift` le glyphe teinté sur le disque de `DecisionMark.glyph` et `DecisionMark.disc`, symbole blanc retiré, diamètre 16 pt et bande 18 pt inchangés. `PhotoListItem` continue d’utiliser cette vue, sans second dessin.

**Checkpoint**: US1 seule, les quatre décisions se distinguent par la forme. Le voile et le cadre cuivre peuvent encore manquer.

---

## Phase 4: User Story 2 - Voir qu’une photo est rejetée sans la perdre (Priority: P1)

**Goal**: Opacité `0.80` sur la couche image des rejets seulement.

**Independent Test**: Rejet avec image à `PhotoVeil.opacity` `0.80` ; conserver, à revoir et sans décision à `1` ; nom, étoiles et icône à `1` ; `CGImage` inchangé.

### Tests

- [X] T006 [P] [US2] Écrire `Tests/MediaHubCullingTests/DecisionVeilTests.swift` : `PhotoVeil.opacity` et `PhotoVeil.target` de [data-model.md](data-model.md) ; transition rejet → conserver → sans décision ; image absente, indisponible et illisible restent à `1` ; réutilisation remet `1` ; l’image décodée comparée avant et après le voile est la même ([contracts/voile.md](contracts/voile.md)).

### Implementation

- [X] T007 [US2] Appliquer `PhotoVeil.opacity` sur `imageLayer` de `TileView` dans `Sources/MediaHubCulling/PhotoGrid.swift`, depuis `configure`, `updateDecision` et `prepareForReuse` de `PhotoItem` et de `PhotoListItem`. Ne pas modifier `Sources/CullingMedia/ThumbnailLoader.swift`.

**Checkpoint**: le voile suit la décision sans rechargement. Le cadre peut encore être pêche.

---

## Phase 5: User Story 3 - Sélectionner sans recolorer la décision (Priority: P1)

**Goal**: Cadre cuivre, épaisseurs actuelles, indépendant de la décision.

**Independent Test**: Une photo de chaque décision, sélectionnée et non sélectionnée ; un groupe avec principale et secondaire ; liste sans fond teinté par la décision.

### Tests

- [X] T008 [P] [US3] Écrire `Tests/MediaHubCullingTests/DecisionSelectionChromeTests.swift` : `SelectionChrome.borderWidth` `0`, `3` et `1`, `SelectionChrome.borderColor` cuivre, `SelectionChrome.role` et `SelectionChrome.secondaryMark` selon [data-model.md](data-model.md) ; une rejetée sélectionnée garde le cadre à opacité pleine et son voile ; changer la sélection ne change pas `DecisionMark` ([contracts/selection.md](contracts/selection.md)).

### Implementation

- [X] T009 [US3] Passer le cadre de `TileView.applyChrome` dans `Sources/MediaHubCulling/PhotoGrid.swift` au cuivre, épaisseurs inchangées. Laisser la coche secondaire pêche, hors du voile, distincte de `DecisionMark.disc`. Ne pas ajouter de fond de ligne coloré par la décision.

**Checkpoint**: US1 à US3 sont utilisables ensemble. L’inspecteur a encore les anciennes teintes de boutons.

---

## Phase 6: User Story 4 - Commander la décision dans l’inspecteur (Priority: P2)

**Goal**: Commandes bronze, états distincts, ligne d’état alignée sur les vignettes.

**Independent Test**: Trois commandes en `#C8825F` ; actif, survol et inactif diffèrent par le style déjà résolu ; la ligne d’état suit `DecisionMark.glyph`.

### Tests

- [X] T010 [P] [US4] Écrire `Tests/MediaHubCullingTests/DecisionCommandBronzeTests.swift` : `InspectorCommand.iconColor` identique pour `keep`, `maybe` et `reject` ; `InspectorCommand.state` `idle`, `hover`, `active` et `disabled` ne partagent pas le même couple fond, contour, soulignement et opacité ([data-model.md](data-model.md), [contracts/inspecteur.md](contracts/inspecteur.md)).

### Implementation

- [X] T011 [US4] Dans `Sources/MediaHubCulling/DecisionCommandBar.swift`, teinter les icônes de `DecisionChoiceCard` avec `Theme.copper`. Dans `Sources/MediaHubCulling/DecisionPanel.swift`, teinter la ligne d’état avec `DecisionMark.glyph`, et `Theme.textTertiary` quand `DecisionMark.decision` est `none`. Ne pas modifier `PhotoViewer.swift` ni `PhotoComparison.swift`.

**Checkpoint**: l’inspecteur et les vignettes racontent la même décision. Les annonces de sélection peuvent encore manquer en liste.

---

## Phase 7: User Story 5 - Annoncer, réutiliser, ne rien écrire (Priority: P2)

**Goal**: Deux faits accessibles, cellules propres, visualiseur et caches hors du voile.

**Independent Test**: Libellés avec `AccessibleFacts.decisionText` et `AccessibleFacts.selectionText` ; après réutilisation, filtre et changement de mode, la cellule montre la photo entrante ; les vues fidèles n’ont pas le voile.

### Tests

- [X] T012 [P] [US5] Écrire `Tests/MediaHubCullingTests/DecisionAccessibilityTests.swift` : les quatre `AccessibleFacts.decisionText` et les trois `AccessibleFacts.selectionText` de [data-model.md](data-model.md), en grille et en liste, y compris photo principale et sans décision ([contracts/selection.md](contracts/selection.md)).
- [X] T013 [P] [US5] Étendre `Tests/MediaHubCullingTests/DecisionVeilTests.swift` : après défilement simulé, filtre et passage grille / liste, `PhotoVeil.opacity`, `DecisionMark.hidden` et `SelectionChrome.borderWidth` sont ceux de la photo entrante ; l’aperçu, la vue agrandie et la comparaison ne lisent pas `PhotoVeil.opacity`.

### Implementation

- [X] T014 [US5] Annoncer les deux faits dans `PhotoItem` et `PhotoListItem.announce` de `Sources/MediaHubCulling/PhotoGrid.swift`, sans retirer les libellés de décision déjà assertés par `Tests/MediaHubCullingTests/DecisionGridTests.swift`. Remettre voile, icône et cadre dans `prepareForReuse` avant la photo suivante.

**Checkpoint**: les cinq histoires tiennent. Il reste la passe complète, l’index des tests et l’essai manuel.

---

## Phase 8: Polish

**Purpose**: Fermer sans déclarer l’essai visuel fait.

- [X] T015 [P] Écrire `Tests/MediaHubCullingTests/DecisionMarkSnapshotTests.swift`, ignoré sans `CULLING_DECISION_MARK_SNAPSHOT` : produire les six PNG nommés dans [quickstart.md](quickstart.md). Le commentaire du test dit que ces fichiers sont des captures hors écran, pas une validation de lisibilité, et que `Maquette/decision.png` n’est pas une oracle.
- [X] T016 [P] Ajouter une ligne pour ces tests et la variable de capture dans `Tests/README.md`.
- [X] T017 Lancer les filtres de [quickstart.md](quickstart.md), puis une fois `swift test` et une fois `swift build`. Pas de mutation. Pas de `Scripts/install-app.sh`. Ne pas cocher les sections 1 à 7 de [quickstart.md](quickstart.md) : elles attendent une personne dans la vraie fenêtre. Rédiger `verification.md` seulement à cette clôture, en séparant tests, captures et essai manuel.

---

## Dependencies & Execution Order

### Phase Dependencies

- Setup (T001) avant le fondationnel.
- Fondationnel (T002, T003) avant toute histoire. T003 après T002.
- US1 (T004, T005) avant US2, US3 et US5 sur `PhotoGrid.swift`.
- US4 (T010, T011) peut démarrer après T003, en parallèle de US1, parce qu’elle ne touche pas `PhotoGrid.swift`.
- US5 après US2 et US3 : elle assert le voile et le cadre ensemble.
- Polish après les histoires retenues. T015 et T016 sont parallèles entre elles, après T014. T017 après les deux.

### User Story Dependencies

- **US1** : après T003. Pas de dépendance d’histoire.
- **US2** : après US1. Le voile se teste avec les décisions déjà dessinées ; le test T006 peut être écrit dès T003.
- **US3** : après US1 pour le même fichier. Indépendant du voile sur le principe ; le test de la rejetée sélectionnée suppose T007.
- **US4** : après T003 seulement.
- **US5** : après US2 et US3 pour l’implémentation dans `PhotoGrid.swift`. T012 peut être écrit plus tôt.

### Within Each User Story

- Le test de l’histoire est écrit pour échouer, puis l’implémentation le fait passer.
- Ne pas affaiblir `DecisionGridTests` ni l’assertion de teinte de `DecisionPresentationTests`.

### Parallel Opportunities

- T010 en parallèle de T004–T009.
- T012 en parallèle de T006 et T008 (fichiers de tests différents).
- T015 et T016 en parallèle une fois T014 fait.
- T006, T008 et T004 touchent des fichiers de tests différents : ils peuvent s’écrire en parallèle après T003. Leurs implémentations dans `PhotoGrid.swift` restent en série : T005, puis T007, puis T009, puis T014.

---

## Parallel Example: User Story 4 pendant la grille

```text
T003 terminé
  T004 et T005 : repères dans PhotoGrid.swift
  T010 et T011 : commandes bronze dans DecisionCommandBar.swift et DecisionPanel.swift
```

## Implementation Strategy

### MVP

T001 à T005. Quatre décisions lisibles par la forme, grille et liste. Le cadre est encore pêche et le voile absent : le montrer comme un jalon, pas comme la slice finie. US2 et US3 sont aussi P1 ; la slice livrable les inclut (jusqu’à T009), puis US4 et US5.

### Incrément

1. Style unique (T001–T003).
2. Repères (T004–T005).
3. Voile (T006–T007).
4. Cadre (T008–T009).
5. Inspecteur (T010–T011), dès que T003 est fait.
6. Annonces et réutilisation (T012–T014).
7. Captures, index, une passe (T015–T017). L’essai de quickstart.md reste à la personne.

## Notes

- 17 tâches. US1 : 2. US2 : 2. US3 : 2. US4 : 2. US5 : 3. Setup 1, fondation 2, polish 3.
- `[P]` seulement si le fichier n’est pas déjà tenu par une tâche inachevée.
- Aucune tâche n’installe l’application ni ne modifie `Scripts/`.
