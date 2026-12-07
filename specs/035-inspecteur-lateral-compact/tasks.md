---
description: "Tâches de l’inspecteur latéral compact"
---

# Tasks: Inspecteur latéral compact

**Input**: Design documents from `/specs/035-inspecteur-lateral-compact/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Demandés par la spécification et par [quickstart.md](quickstart.md). Les écrire d’abord ; ils échouent avant l’implémentation qu’ils décrivent.

**Organization**: Une phase par histoire. US1 aligne les lignes et mémorise le dépliage. US2 remplit les résumés fermés. US3 branche les actions existantes et laisse absents les ajouts qui n’existent pas. US4 couvre le clavier, la largeur et les captures.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier différent, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: US1…US4 dans les phases d’histoires seulement
- Chaque tâche nomme un fichier

## Path Conventions

Application existante : `Sources/MediaHubCulling/`, `Sources/CullingMedia/`, `Tests/MediaHubCullingTests/`. Pas de nouveau paquet. `Sources/CullingCore/`, `Sources/MediaHubCulling/Theme.swift` et `Scripts/` restent inchangés.

## Phase 1: Setup

**Purpose**: Réserver l’emplacement des captures opt-in, sans lancer l’interface.

- [X] T001 Créer `specs/035-inspecteur-lateral-compact/captures/.gitkeep` pour les PNG nommés dans `specs/035-inspecteur-lateral-compact/quickstart.md`

---

## Phase 2: Foundational

**Purpose**: Règles pures du résumé et du dépliage. Aucune histoire ne commence avant cette phase.

**⚠️ CRITICAL**: Les quatre histoires lisent ces types. L’interface ne les montre pas encore.

- [X] T002 [P] Écrire les tests qui échouent de `ResumeMotsCles.visibleCount` et `ResumeMotsCles.hiddenCount` dans `Tests/MediaHubCullingTests/InspectorSummaryTests.swift` : six largeurs dont deux tiennent avec « +N », tout tient sans « +N », un seul libellé plus large que le créneau, l’ordre d’entrée conservé. Citer `specs/035-inspecteur-lateral-compact/data-model.md`
- [X] T003 [P] Écrire les tests qui échouent de l’état pur dans `Tests/MediaHubCullingTests/InspectorFoldTests.swift` : les cinq booléens partent à faux et s’inversent seuls ; `calculationDetailsOpen` reste vrai quand `technicalOpen` passe à faux ; `CompteurCollections.count` ignore une collection intelligente ; `CompteurPersonnes.count` est absent pour une lecture à venir, non lue ou vide incomplète, et vaut 0 pour un vide sans réserve ; `StatutLecture.text` reprend une phrase existante et n’est pas « Aucun mot-clé » sur l’en-tête fermé ; `MarqueAvertissement.visible` n’est vrai qu’avec un résumé et un avis déjà existant. Citer `specs/035-inspecteur-lateral-compact/data-model.md`
- [X] T004 Faire passer T002 et T003 avec `Sources/MediaHubCulling/InspectorFold.swift`, en citant `specs/035-inspecteur-lateral-compact/data-model.md` : `EtatDepliage.technicalOpen`, `EtatDepliage.keywordsOpen`, `EtatDepliage.collectionsOpen`, `EtatDepliage.peopleOpen`, `EtatDepliage.calculationDetailsOpen`, `ResumeMotsCles.visibleCount`, `ResumeMotsCles.hiddenCount`, `CompteurCollections.count`, `CompteurPersonnes.count`, `StatutLecture.text`, `MarqueAvertissement.visible`. Aucune de ces valeurs n’est écrite dans le catalogue

**Checkpoint**: Les règles sont vraies sans fenêtre. L’inspecteur a encore sa forme actuelle.

---

## Phase 3: User Story 1 - Reconnaître quatre sections alignées (Priority: P1) 🎯 MVP

**Goal**: Quatre en-têtes de même tenue, sans encadré technique, plusieurs sections ouvertes ensemble, état conservé d’une photo à l’autre.

**Independent Test**: Ouvrir Détails techniques et Mots-clés, changer de photo : les deux restent ouverts. Les hauteurs d’en-tête sont égales à un point près. Le titre est « Détails techniques ».

### Tests for User Story 1

- [X] T005 [P] [US1] Écrire les tests qui échouent dans `Tests/MediaHubCullingTests/InspectorLayoutTests.swift` : fenêtre hors écran 1 020 × 640, colonne d’aperçu 340 pt, quatre en-têtes de même hauteur à un point près, séparateurs, absence du fond de carte autour des détails techniques, titre « Détails techniques », `fittingSize` dans la limite déjà tenue par `Tests/MediaHubCullingTests/TechnicalReadingLayoutTests.swift`
- [X] T006 [P] [US1] Étendre `Tests/MediaHubCullingTests/InspectorFoldTests.swift` : après trois changements de photo, `EtatDepliage.technicalOpen` et `EtatDepliage.keywordsOpen` restent ceux choisis avant le déplacement ; la décision, la note et les appartenances de la photo sont identiques avant et après dix bascules. Citer ces deux champs dans `specs/035-inspecteur-lateral-compact/data-model.md`

### Implementation for User Story 1

- [X] T007 [US1] Dessiner la ligne commune dans `Sources/MediaHubCulling/InspectorSection.swift` et l’utiliser dans `Sources/MediaHubCulling/PhotoPreview.swift` : chevron et titre dans un seul bouton, résumé et commande en dehors. Tenir `EtatDepliage` sur `PhotoPreview`, au-dessus de l’identité de photo de `PreviewBody`. Citer `specs/035-inspecteur-lateral-compact/data-model.md` : `EtatDepliage.technicalOpen`, `EtatDepliage.keywordsOpen`, `EtatDepliage.collectionsOpen`, `EtatDepliage.peopleOpen`, `EtatDepliage.calculationDetailsOpen`. Donner à `TechnicalCopy.title` la valeur « Détails techniques » dans `Sources/CullingMedia/TechnicalJob.swift`. Laisser `detailsTitle`, `readAction`, `rereadAction`, `runningAction` et `cancelAction` inchangés. Ne pas modifier `Sources/MediaHubCulling/Theme.swift`
- [X] T008 [US1] Faire passer T005 et T006. Le contenu déplié peut encore être l’actuel ; les résumés de la phase suivante ne sont pas exigés ici

**Checkpoint**: US1 se regarde avec des sections vides. Le changement de photo ne referme pas.

---

## Phase 4: User Story 2 - Lire le résumé sans ouvrir (Priority: P1)

**Goal**: Pastilles sur une ligne, « +N », compteurs y compris 0, phrases courtes seulement quand un zéro serait faux.

**Independent Test**: Six mots-clés, aucune collection, aucune personne, lecture terminée : pastilles et « +N », deux compteurs à 0, aucune des trois phrases vides sur les lignes fermées. Une photo pas encore lue montre la phrase d’attente.

### Tests for User Story 2

- [X] T009 [US2] Étendre `Tests/MediaHubCullingTests/InspectorLayoutTests.swift` : ligne fermée sans « Aucun mot-clé », « Dans aucune collection. » ni « Aucune personne inscrite » ; `CompteurCollections.count` et `CompteurPersonnes.count` visibles y compris à 0 dans le cas terminé ; `StatutLecture.text` pour l’attente et pour « Aucun mot-clé lu » ; `MarqueAvertissement.visible` à côté de pastilles quand l’avis IPTC existe déjà ; « +N » égal à `ResumeMotsCles.hiddenCount`. Citer ces champs dans `specs/035-inspecteur-lateral-compact/data-model.md` et `specs/035-inspecteur-lateral-compact/contracts/resumes.md`

### Implementation for User Story 2

- [X] T010 [US2] Brancher les résumés dans `Sources/MediaHubCulling/KeywordPanel.swift`, `Sources/MediaHubCulling/CollectionMembershipPanel.swift` et `Sources/MediaHubCulling/PersonPanel.swift`, selon `specs/035-inspecteur-lateral-compact/contracts/resumes.md`. Section ouverte : les pastilles et « +N » quittent l’en-tête ; le compteur de collections et de personnes peut y rester. Réutiliser `KeywordPanel.statusText` et `PeopleText.status` pour `StatutLecture.text`. Faire passer T009

**Checkpoint**: Les lignes fermées disent vrai. Les actions de la phase suivante ne sont pas encore séparées du repliage.

---

## Phase 5: User Story 3 - Agir sans inventer de fonction (Priority: P1)

**Goal**: Le « + » des collections ouvre le sélecteur existant. Mots-clés et personnes n’ont pas d’ajout. Les gestes ne se mélangent pas. Sélection vide et sélection multiple restent.

**Independent Test**: Section Collections fermée, le « + » ouvre le menu et la laisse fermée. Une pastille filtre sans déplier. « +N » déplie. Aucun libellé « Ajouter un mot-clé » ni « Associer une personne ».

### Tests for User Story 3

- [X] T011 [P] [US3] Étendre `Tests/MediaHubCullingTests/InspectorLayoutTests.swift` : activer « + » ne change pas `EtatDepliage.collectionsOpen` ; activer une pastille ne change pas `EtatDepliage.keywordsOpen` ; activer « +N » met `keywordsOpen` à vrai ; le libellé accessible du « + » est « Ajouter à une collection » ; les libellés « Ajouter un mot-clé » et « Associer une personne » sont absents ; le contenu du menu reste les collections manuelles, l’entrée déjà contenante inactive et « Nouvelle collection… » ; la phrase « Ajouter à une collection… » n’est pas répétée dans le contenu ouvert
- [X] T012 [P] [US3] Étendre `Tests/MediaHubCullingTests/InspectorFoldTests.swift` : sans photo, les trois sections Mots-clés, Collections et Personnes sont absentes et les commandes techniques restent ; à deux photos, la ligne Collections est absente et `GroupActionText.addMenu` reste dans `Sources/MediaHubCulling/GroupActionPanel.swift` ; ouvrir et fermer n’appelle pas l’ajout, le retrait, le filtre, la décision ni la note

### Implementation for User Story 3

- [X] T013 [US3] Dans `Sources/MediaHubCulling/CollectionMembershipPanel.swift`, faire du « + » le menu existant, sans second bouton dans le contenu, selon `specs/035-inspecteur-lateral-compact/contracts/actions.md`. Dans `Sources/MediaHubCulling/KeywordPanel.swift` et `Sources/MediaHubCulling/PersonPanel.swift`, garder le filtre, la vue de personne, « Copier le nom » et les avis, sans bouton d’ajout. Dans `Sources/MediaHubCulling/PhotoPreview.swift`, laisser la branche sans photo et la branche `selectionCount >= 2` aux règles actuelles, avec le titre « Détails techniques ». Ne pas modifier `Sources/MediaHubCulling/GroupActionPanel.swift`, `Sources/MediaHubCulling/DecisionPanel.swift` ni `Sources/MediaHubCulling/PhotoComparison.swift`. Faire passer T011 et T012

**Checkpoint**: Toutes les actions déjà livrées répondent. Aucune fonction d’ajout nouvelle n’existe.

---

## Phase 6: User Story 4 - Atteindre les commandes dans un panneau étroit (Priority: P2)

**Goal**: Clavier, focus visible, état annoncé, libellés longs, captures des cas demandés.

**Independent Test**: À 1 020 × 640, un mot-clé plus long que la ligne laisse « +N » et le « + » visibles. Tab atteint le repliage, « +N » et « + ». Activer « + » ne déplie pas.

### Tests for User Story 4

- [X] T014 [P] [US4] Étendre `Tests/MediaHubCullingTests/InspectorLayoutTests.swift` : zone du « + » et de « +N » d’au moins 28 × 28 pt, ligne d’au moins 32 pt, mot-clé et nom très longs tronqués sans pousser le chevron ni le « + » hors de la colonne de 340 pt, libellés d’accessibilité du repliage (titre et état), de « +N » (nombre masqué et dépliage) et du « + » (« Ajouter à une collection »), focus visible sur ces commandes. Les boutons de `Sources/MediaHubCulling/DecisionPanel.swift` restent non focalisables
- [X] T015 [P] [US4] Écrire `Tests/MediaHubCullingTests/InspectorSnapshotTests.swift`, ignoré sans `CULLING_INSPECTOR_SNAPSHOT` : produire dans le dossier donné les sept PNG de `specs/035-inspecteur-lateral-compact/quickstart.md` (`ferme-vide.png`, `ferme-rempli.png`, `ferme-plus-n.png`, `ouvert-vide.png`, `ouvert-rempli.png`, `etroit-long.png`, `apres-changement.png`)

### Implementation for User Story 4

- [X] T016 [US4] Rendre focalisables, dans l’ordre du contrat `specs/035-inspecteur-lateral-compact/contracts/ligne.md`, les commandes des quatre sections dans `Sources/MediaHubCulling/InspectorSection.swift`, `Sources/MediaHubCulling/KeywordPanel.swift`, `Sources/MediaHubCulling/CollectionMembershipPanel.swift`, `Sources/MediaHubCulling/PersonPanel.swift` et le contenu technique de `Sources/MediaHubCulling/PhotoPreview.swift`. Ne pas donner le focus à l’inspecteur lors d’un changement de photo. Ne pas modifier `Sources/MediaHubCulling/PhotoGrid.swift`. Faire passer T014 et T015

**Checkpoint**: Le clavier et la largeur minimale sont couverts par les tests de disposition. VoiceOver reste un essai séparé, décrit dans `quickstart.md`.

---

## Phase 7: Polish

**Purpose**: Une compilation, une passe complète, et la preuve que le hors-périmètre n’a pas bougé.

- [X] T017 Lancer les commandes de `specs/035-inspecteur-lateral-compact/quickstart.md` : filtres `InspectorSummaryTests`, `InspectorFoldTests`, `InspectorLayoutTests`, puis `swift build`, puis `swift test`. Si une assertion ancienne change, ce n’est que parce que la ligne fermée ou la carte a changé, et le noter dans `specs/035-inspecteur-lateral-compact/verification.md` au moment de la livraison, pas avant
- [X] T018 Vérifier que `Scripts/run-app.sh`, `Scripts/install-app.sh`, `Sources/MediaHubCulling/Theme.swift`, `Sources/CullingCore/` et `Sources/MediaHubCulling/DecisionPanel.swift` n’ont pas été modifiés par cette slice. Aucune installation dans `/Applications`

---

## Dependencies

- T002 et T003 avant T004. T004 avant toute histoire.
- US1 avant US2, US3 et US4. US2 avant US3, parce que « +N » et les compteurs sont le support des gestes. US3 avant US4, parce que le clavier porte sur les commandes réelles.
- US1 est le MVP : lignes alignées et mémoire du dépliage, même si les résumés sont encore vides.

## Parallel execution

- Phase 2 : T002 et T003 ensemble, puis T004.
- US1 : T005 et T006 ensemble, puis T007 et T008.
- US3 : T011 et T012 ensemble, puis T013.
- US4 : T014 et T015 ensemble, puis T016.

## Implementation strategy

Livrer US1 et l’essayer sur des sections vides. Enchaîner US2 pour les résumés, US3 pour les actions, US4 pour le clavier et les captures. La passe complète est unique, en fin de slice, sauf échec qui justifie de la relancer.

## Format validation

Les dix-huit tâches ont une case, un identifiant T001…T018, un fichier, et une étiquette d’histoire seulement dans les phases US1 à US4. `[P]` n’apparaît que sur des fichiers distincts.
