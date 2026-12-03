# Tasks: Notation par étoiles

**Input**: Design documents from `/specs/018-star-rating/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/notation.md, quickstart.md

**Tests**: demandés. Données temporaires seulement. Aucune bibliothèque réelle, aucune application installée.

**Organization**: une histoire à la fois. L'histoire 1 est visible seule. Le point de coupe utile est après l'histoire 2 : la note dure et n'écrit aucun fichier.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier différent, sans dépendance à une tâche inachevée
- **[Story]**: [US1] … [US4] seulement dans les phases d'histoire

## Phase 1: Préparation

**Purpose**: savoir ce qui devra changer avant d'écrire le schéma

- [X] T001 Relever la liste fermée de `specs/018-star-rating/research.md` (section 10) : `Tests/CullingCoreTests/RelaunchTests.swift`, `Tests/CullingCoreTests/PeriodIndexTests.swift`, `Tests/CullingCoreTests/KeywordCatalogTests.swift`, `Tests/CullingCoreTests/CollectionCatalogTests.swift`, `Tests/CullingCoreTests/ManualCollectionCatalogTests.swift`, `Tests/CullingCoreTests/PeopleCatalogTests.swift`, `Tests/CullingCoreTests/RelocationCatalogTests.swift`, `Tests/MediaHubCullingTests/DecisionPresentationTests.swift`
- [X] T002 [P] Faire passer `Tests/MediaHubCullingTests/DecisionPresentationTests.swift` sur le code actuel et repérer les assertions « réservé » et « pas un bouton », sans les modifier dans cette tâche

---

## Phase 2: Fondations

**Purpose**: une note d'une photo peut être écrite, refusée si elle est illégale, et résumée. Aucune rangée active tant que l'histoire 1 n'est pas là.

- [X] T003 [P] Écrire les tests d'une photo dans `Tests/CullingCoreTests/RatingCatalogTests.swift` : migration seule, contraintes, absence de ligne, non-réécriture, `cull_decision` identique à l'octet, photo absente, deux bibliothèques
- [X] T004 Implémenter `PhotoRating`, `RatingChange` et l'écriture d'une photo dans `Sources/CullingCore/PhotoRating.swift`, `Sources/CullingCore/CatalogRatings.swift`, et enregistrer `v10-cull-rating` dans `Sources/CullingCore/Catalog.swift`. Contraintes de [data-model.md](data-model.md) laissées telles quelles : `PhotoRating.value`, `RatingChange.photoID`, `RatingChange.stars`, `cull_rating.asset_id`, `cull_rating.stars`, `cull_rating.updated_at`
- [X] T005 Ajuster seulement l'inventaire de tables et l'identifiant de dernière migration dans `Tests/CullingCoreTests/RelaunchTests.swift`, `Tests/CullingCoreTests/PeriodIndexTests.swift`, `Tests/CullingCoreTests/KeywordCatalogTests.swift`, `Tests/CullingCoreTests/CollectionCatalogTests.swift`, `Tests/CullingCoreTests/ManualCollectionCatalogTests.swift`, `Tests/CullingCoreTests/PeopleCatalogTests.swift` et `Tests/CullingCoreTests/RelocationCatalogTests.swift`. `PeriodIndexTests` compte 10 migrations. `RelocationCatalogTests` compte 10 lignes de `grdb_migrations`. Les comparaisons d'octets de `cull_decision` restent
- [X] T006 [P] Écrire les tests de résumé dans `Tests/CullingMediaTests/RatingRulesTests.swift` : uniforme, mélange, comptes nuls absents, ordre de 5 vers « sans note », phrase de `contracts/notation.md`
- [X] T007 Implémenter `GroupRatingSummary` dans `Sources/CullingMedia/GroupRatingSummary.swift`, selon `data-model.md` section 5
- [X] T008 [P] Écrire les tests de caractère dans `Tests/MediaHubCullingTests/RatingShortcutTests.swift` : `0` efface, `1` à `5` posent, `&` et `6` ne posent rien
- [X] T009 Ajouter la reconnaissance du caractère produit dans `Sources/MediaHubCulling/DecisionShortcut.swift`, sous `isAllowed`, sans prendre P, R, X, U, C, Z, Espace, Échap ni Tab

**Checkpoint**: le catalogue d'une photo est prouvé. L'interface ne note pas encore.

---

## Phase 3: User Story 1 - Noter la photo sélectionnée (Priority: P1)

**Goal**: rangée sous les trois boutons, pose, changement, effacement, touches gardées, pas d'avance

**Independent Test**: clic sur la troisième étoile, touche 5, touche 0, décision inchangée, case d'avance cochée et sélection immobile (`quickstart.md`, contrôle 1, sans le P final)

- [X] T010 [P] [US1] Écrire les tests d'une photo dans `Tests/MediaHubCullingTests/RatingModelTests.swift` : poser, remplacer, effacer, même valeur, décision intacte, dix notations avec la case d'avance cochée sans changement de sélection, P avance encore une fois, échec sans changement affiché, photo disparue
- [X] T011 [P] [US1] Étendre `Tests/MediaHubCullingTests/RatingShortcutTests.swift` : répétition, Commande, Option, Contrôle, feuille, panneau, fenêtre inactive, aucune sélection, vingt chiffres dans un champ de saisie qui restent du texte et ne posent aucune note
- [X] T012 [P] [US1] Écrire `Tests/MediaHubCullingTests/RatingLayoutTests.swift` à 1 020 × 640 et mettre à jour les assertions de règle dans `Tests/MediaHubCullingTests/DecisionPresentationTests.swift` : la rangée reste sous les trois boutons et au-dessus de « Sans décision » ; elle est une commande ; le texte « Sans note » ou « n étoiles » se lit sans la couleur
- [X] T013 [US1] Remplacer l'emplacement réservé par les boutons `decision-rating-star-1` … `decision-rating-star-5` et `decision-rating-clear` dans `Sources/MediaHubCulling/DecisionCommandBar.swift`, textes de `contracts/notation.md`, sans prendre le focus
- [X] T014 [US1] Ajouter `rate` pour une photo dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : cible capturée, observation, pas de `selectPhoto(after:)`, incrément de révision sans enregistrer d'annulation. Ajouter la phrase d'aide dans `Sources/MediaHubCulling/DecisionPanel.swift`
- [X] T015 [US1] Envoyer `0` à `5` depuis `Sources/MediaHubCulling/PhotoGrid.swift` et ajouter « 1–5 noter » et « 0 sans note » dans `Sources/MediaHubCulling/DecisionPanel.swift` (`ShortcutHint`)
- [X] T016 [US1] Tant que l'histoire 4 n'est pas faite, laisser la rangée inactive dans `Sources/MediaHubCulling/GroupActionPanel.swift` : elle ne note pas la photo principale à la place du groupe. Garde de séquence seulement : T024 l'enlève, et le comportement livré est FR-009

**Checkpoint**: une photo se note dans la grille. Le groupe ne ment pas.

---

## Phase 4: User Story 2 - Retrouver la note, sans toucher aux fichiers (Priority: P2)

**Goal**: relance, ancien catalogue, fichier et étoile de fichier intacts

**Independent Test**: trois notes, une effacée, réouverture ; un JPEG synthétique avec `xmp:Rating` reste « Sans note » ; empreinte de dossier identique

- [X] T017 [P] [US2] Étendre `Tests/CullingCoreTests/RatingCatalogTests.swift` pour un catalogue arrêté avant `v10-cull-rating`, la réouverture, et vingt notes. Écrire `Tests/CullingMediaTests/RatingMetadataIsolationTests.swift` : découverte et lecture de mots-clés d'un JPEG synthétique portant `xmp:Rating`, zéro ligne de note, dossier inchangé
- [X] T018 [US2] Publier l'observation des notes dans `Sources/CullingCore/CatalogRatings.swift` et la reprendre au choix de bibliothèque dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`. N'ajouter aucune lecture de métadonnées dans `Sources/CullingMedia/`

**Checkpoint**: la note survit, le fichier non.

---

## Phase 5: User Story 3 - Vue agrandie et comparaison (Priority: P3)

**Goal**: la photo affichée, puis le volet actif seulement

**Independent Test**: 4 en vue agrandie reste au retour ; en comparaison, cinq notes du volet actif laissent l'autre volet identique ; pas d'avance

- [X] T019 [P] [US3] Étendre `Tests/MediaHubCullingTests/RatingModelTests.swift` et `Tests/MediaHubCullingTests/RatingShortcutTests.swift` : vue agrandie, cinq notes du volet actif, volet inactif inchangé, avance absente
- [X] T020 [US3] Envoyer `0` à `5` depuis le volet actif de `Sources/MediaHubCulling/ViewerCanvas.swift`, et dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` noter `selectedPhotoID` dès que la vue agrandie ou la comparaison est ouverte

**Checkpoint**: les deux vues notent la bonne photo.

---

## Phase 6: User Story 4 - Groupe, mélange, annulation protégée (Priority: P4)

**Goal**: une note pour la sélection fixée, mélange visible, annulation qui refuse d'écraser

**Independent Test**: 5, 1 et « Sans note » affichent le mélange ; 3 les aligne ; Annuler les rend ; une note ensuite bloque l'annulation sans rien écrire

- [X] T021 [P] [US4] Écrire `Tests/MediaHubCullingTests/RatingGroupTests.swift` et les cas de groupe de `Tests/CullingCoreTests/RatingCatalogTests.swift` : transaction, aller-retour, photo absente, erreur sans aucune ligne changée, cible fixée, annulation refusée après une décision ou une note
- [X] T022 [US4] Implémenter `setRatings` dans `Sources/CullingCore/CatalogRatings.swift`. Contraintes de [data-model.md](data-model.md) laissées telles quelles : `RatingChange.photoID`, `RatingChange.stars`, `PreviousRating.photoID`, `PreviousRating.stars`, `cull_rating.asset_id`, `cull_rating.stars`, `cull_rating.updated_at`. Une erreur n'écrit rien
- [X] T023 [US4] Écrire les phrases de `contracts/notation.md` dans `Sources/MediaHubCulling/RatingText.swift` et les montrer dans `Sources/MediaHubCulling/GroupActionPanel.swift`
- [X] T024 [US4] Brancher `rate` sur la cible de groupe, le souvenir distinct d'une décision, et l'annulation protégée dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`. Activer la rangée dans `Sources/MediaHubCulling/GroupActionPanel.swift`
- [X] T025 [US4] Dans `Sources/MediaHubCulling/PhotoGrid.swift`, envoyer `0` à `5` au groupe quand au moins deux photos sont sélectionnées, hors vue agrandie et hors comparaison

**Checkpoint**: le groupe est honnête et annulable une fois.

---

## Phase 7: Démonstration, mutations, passe

**Purpose**: essai court et protections critiques, puis arrêt

- [X] T026 [P] Ajouter `--stars` à `Scripts/demo-library.sh` et les gardes dans `Tests/CullingMediaTests/RatingDemoFixturesTests.swift` et `Tests/CullingMediaTests/RatingFixtureExportTests.swift` (`CULLING_EXPORT_STARS`). Six JPEG sous `/tmp`, le dernier avec une étoile dans le fichier. Aucun `rm -rf`
- [X] T027 [P] Exécuter N01 et N02 sur une copie jetable, selon `specs/018-star-rating/plan.md`, avec SHA-256 avant et après. Ne pas modifier le checkout de travail. Consulter le résultat dans `specs/018-star-rating/verification.md` une fois l'implémentation faite
- [X] T028 Ajouter une ligne pour ces tests dans `tests/README.md`, sans réécrire l'historique des slices
- [X] T029 Lancer une fois `swift test` et une fois `swift build` depuis la racine `Package.swift`. Ne pas ouvrir de bibliothèque réelle et ne pas lancer l'application à la place des tests
- [X] T030 Consulter la validation manuelle du 2026-12-03 dans `verification.md`, distincte des tests. Les cinq contrôles de `quickstart.md` passent. La variante ambiguë d'annulation après modification ultérieure n'a pas été validée manuellement. La commande d'ouverture reste `./Scripts/run-app.sh`

## Phase 8: Note protégée lors d'un rapprochement

**Purpose**: une note ne devient pas inaccessible après un rapprochement. Même protections qu'une décision, sans nouvelle règle d'identité.

- [X] T031 Protéger `cull_rating` comme une décision : même identifiant après un renommage reconnu, candidat déjà noté non fusionné, note trop ancienne mise à part, dans `Sources/CullingCore/CatalogRelocation.swift`
- [X] T032 Choix explicite, journal et restitution dans `Sources/CullingCore/CatalogRelocationProposals.swift` et `Sources/CullingCore/RelocationProposals.swift`. Champs de preuve optionnels, version de preuve inchangée
- [X] T033 Montrer le conflit de note avant le rattachement, et refuser Défaire si la note a changé depuis, dans `Sources/MediaHubCulling/RelocationProposalViews.swift` et `Sources/MediaHubCulling/RelocationSheet.swift`
- [X] T034 Écrire `Tests/CullingCoreTests/RatingRelocationTests.swift` : conservation, refus de fusion automatique, choix, notes égales, restitution, refus après une modification ultérieure

---

## Dependencies & Execution Order

### Phase Dependencies

- Phase 1 → Phase 2 → Phase 3. Les phases 4 et 5 peuvent suivre la phase 3 dans n'importe quel ordre. La phase 6 suit les phases 2 et 3. La phase 7 suit la phase 6.

### User Story Dependencies

- **US1** : après les fondations. Visible seule.
- **US2** : après US1. Prouve la durée et l'isolation.
- **US3** : après US1. Ne dépend pas de US2.
- **US4** : après US1 et `setRatings`. Ne dépend pas de US3.

### Parallel Opportunities

- T003, T006 et T008 ensemble.
- T010, T011 et T012 ensemble.
- T017 pendant T019, après US1.
- T026 et T027 ensemble, après les tests qu'ils couvrent. T027 ne part que d'une copie.

---

## Parallel Example: User Story 1

```text
T010 Tests/MediaHubCullingTests/RatingModelTests.swift
T011 Tests/MediaHubCullingTests/RatingShortcutTests.swift
T012 Tests/MediaHubCullingTests/RatingLayoutTests.swift
```

Ensuite T013, T014, T015, T016 dans cet ordre.

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phases 1 et 2.
2. Phase 3.
3. Arrêter et regarder une photo : poser, changer, effacer, ne pas avancer.

### Coupe utile

US1 puis US2 : la note est encore là au relancement, et le dossier n'a pas changé. US3 et US4 s'ajoutent sans revenir sur cette preuve.

### Arrêt

Cette liste ne s'exécute pas dans la préparation. Pas de commit, pas de push, pas de migration sur un catalogue réel.
