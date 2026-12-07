---
description: "Tâches de la gestion des mots-clés depuis l’inspecteur"
---

# Tasks: Gestion des mots-clés depuis l’inspecteur

**Input**: Design documents from `/specs/036-mots-cles-inspecteur/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Demandés par la spécification et par [quickstart.md](quickstart.md). Les écrire d’abord ; ils échouent avant l’implémentation qu’ils décrivent.

**Organization**: Une phase par histoire. US1 consulte. US2 ajoute un mot-clé connu. US3 crée. US4 retrouve l’association. US5 tient le clavier. US6 décide l’écriture. US7 écrit dans les fichiers pris en charge. L’exception 2.10.0 est en vigueur.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier différent, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: US1…US5 dans les phases d’histoires seulement
- Chaque tâche nomme un fichier

## Path Conventions

Application existante : `Sources/CullingCore/`, `Sources/MediaHubCulling/`, `Tests/CullingCoreTests/`, `Tests/MediaHubCullingTests/`. Pas de nouveau paquet. `Sources/MediaHubCulling/Theme.swift`, `Scripts/run-app.sh` et `Scripts/install-app.sh` restent inchangés.

## Phase 1: Setup

**Purpose**: Rendre la slice visible dans l’index, sans code produit.

- [ ] T001 Vérifier dans `specs/README.md` que la ligne 036 pointe vers `specs/036-mots-cles-inspecteur/spec.md` et dit la slice spécifiée, pas implémentée. Ne pas y annoncer de tests exécutés. *Remplacée pour la clôture par T022 : la ligne 036 annonce déjà l’implémentation ; cette tâche n’a pas été exécutée telle quelle.*

---

## Phase 2: Foundational

**Purpose**: Identité du nom, table des associations, réunion avec la lecture. Aucune histoire ne commence avant cette phase.

**⚠️ CRITICAL**: US1 à US5 lisent ces types et cette table.

- [X] T002 [P] Écrire les tests qui échouent de `NomSaisi.cleaned` et `NomSaisi.comparisonKey` dans `Tests/CullingCoreTests/KeywordAssociationRulesTests.swift` : vide, espaces de bord, espaces internes, casse, accent conservé, « / », « | » et « › » restent un seul composant, U+001F retiré. Citer ces deux champs dans `specs/036-mots-cles-inspecteur/data-model.md`
- [X] T003 [P] Écrire les tests qui échouent du catalogue dans `Tests/CullingCoreTests/KeywordAssociationCatalogTests.swift` : migration seule `v18-cull-keyword`, une ligne par couple, seconde association sans nouvelle ligne, transaction annulée sans reste, relecture et reconstruction d’index qui gardent l’association et retirent un mot-clé seulement lu, empreinte du dossier et absence de sidecar tant que l’écriture des mots-clés n’est pas activée, accords des notes et des décisions inchangés par l’association. Citer `specs/036-mots-cles-inspecteur/data-model.md`
- [X] T004 Réaliser `NomSaisi.cleaned` et `NomSaisi.comparisonKey` dans `Sources/CullingCore/KeywordAssociation.swift` pour faire passer T002, en réutilisant `KeywordNormalization` sans nouvelle règle. Citer ces deux champs dans `specs/036-mots-cles-inspecteur/data-model.md`
- [X] T005 Réaliser la migration dans `Sources/CullingCore/Catalog.swift` et les écritures dans `Sources/CullingCore/CatalogKeywordAssociation.swift` pour faire passer T003. Citer `AssociationCulling.asset_id`, `AssociationCulling.path_key`, `AssociationCulling.display_path` et `AssociationCulling.added_at` dans `specs/036-mots-cles-inspecteur/data-model.md`. `storeKeywordRead` et `clearKeywordIndex` dans `Sources/CullingCore/CatalogKeywords.swift` ne suppriment pas ces lignes
- [X] T006 Réunir affichage, liste et filtre dans `Sources/CullingCore/CatalogKeywordAssociation.swift` et `Sources/CullingCore/CatalogKeywords.swift` : une photo sans association locale garde le résultat actuel ; le filtre et les comptes retrouvent aussi `cull_keyword`, parent compris par préfixe, sans compter deux fois. Le contrat est `specs/036-mots-cles-inspecteur/contracts/persistance.md`

**Checkpoint**: Le catalogue temporaire associe, survit à une relecture et filtre. L’inspecteur ne montre encore rien de nouveau.

---

## Phase 3: User Story 1 - Consulter les mots-clés de la sélection (Priority: P1)

**Goal**: La section montre le résumé compact, la liste complète, le vide, l’attente, l’échec et le mélange, et distingue commun et partiel.

**Independent Test**: Associations déjà enregistrées, sélecteur fermé. Six mots-clés donnent des pastilles et « +N » fermés, puis les six ouverts. Une lecture vide ne dit pas l’attente. Deux photos montrent un commun et un partiel.

### Tests for User Story 1

- [X] T007 [P] [US1] Étendre `Tests/CullingCoreTests/KeywordAssociationRulesTests.swift` : `PresenceMotCle.presentCount`, `PresenceMotCle.targetedCount` et `PresenceMotCle.coverage` (`common` seulement si les deux comptes sont égaux) ; `LectureSelection.kind` vaut `empty`, `waiting`, `failed`, `mixed` ou `ready` sans inventer une phrase. Citer ces champs dans `specs/036-mots-cles-inspecteur/data-model.md`
- [ ] T008 [P] [US1] Écrire les tests qui échouent de disposition dans `Tests/MediaHubCullingTests/KeywordAssociationLayoutTests.swift` : ligne fermée sans « Aucun mot-clé » quand c’est vide, phrase d’attente distincte, « +N » ouvre sans filtrer, pastille qui filtre sans déplier, partiel au contour et au libellé accessible, photo principale seule pour les personnes et les détails techniques. Citer `specs/036-mots-cles-inspecteur/contracts/consultation.md`

### Implementation for User Story 1

- [X] T009 [US1] Faire passer T007 avec `PresenceMotCle.pathKey`, `PresenceMotCle.presentCount`, `PresenceMotCle.targetedCount`, `PresenceMotCle.coverage` et `LectureSelection.kind` dans `Sources/CullingCore/KeywordAssociation.swift`. Citer ces champs dans `specs/036-mots-cles-inspecteur/data-model.md`
- [X] T010 [US1] Brancher ce résumé dans `Sources/MediaHubCulling/KeywordPanel.swift` et `Sources/MediaHubCulling/PhotoPreview.swift`. `selectedKeywordInfo` dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` reste celui de la photo principale quand aucune association locale n’existe. Réutiliser `ResumeMotsCles` de `Sources/MediaHubCulling/InspectorFold.swift` sans changer ses invariants

**Checkpoint**: US1 se vérifie avec des lignes déjà écrites par le catalogue. Le « + » peut encore être absent.

---

## Phase 4: User Story 2 - Ajouter un mot-clé déjà connu (Priority: P1)

**Goal**: Le « + » ouvre un sélecteur qui reste ouvert, ajoute plusieurs mots-clés de la bibliothèque à la cible capturée, sans doublon et sans changer le dépliage.

**Independent Test**: Deux photos, un seul sélecteur, deux mots-clés dont un chemin hiérarchique. Changer la sélection entre les deux n’ajoute pas à la nouvelle sélection. Une autre bibliothèque ne propose pas ces mots-clés.

### Tests for User Story 2

- [ ] T011 [P] [US2] Écrire les tests qui échouent dans `Tests/MediaHubCullingTests/KeywordAssociationModelTests.swift` : cible figée, ajout multiple, pas de doublon, partiel complété sans retrait, autre bibliothèque absente, aucune sélection, photo manquante dite à part, échec sans message de succès. Citer `specs/036-mots-cles-inspecteur/contracts/selecteur.md`
- [ ] T012 [P] [US2] Étendre `Tests/MediaHubCullingTests/KeywordAssociationLayoutTests.swift` et ajuster dans `Tests/MediaHubCullingTests/InspectorLayoutTests.swift` seulement les assertions qui interdisent le libellé « Ajouter un mot-clé » : le « + » ne change pas le dépliage, « +N » n’ouvre pas le sélecteur, les deux zones font au moins 28 × 28 pt. Ne pas affaiblir les assertions de collections, de personnes et de détails techniques

### Implementation for User Story 2

- [X] T013 [US2] Capturer la cible et associer un `path_key` déjà connu dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`. Citer `CibleAjout.photoIDs` et `CibleAjout.libraryID` dans `specs/036-mots-cles-inspecteur/data-model.md`. L’écriture passe par `Sources/CullingCore/CatalogKeywordAssociation.swift`
- [X] T014 [US2] Dessiner le sélecteur dans `Sources/MediaHubCulling/KeywordAssociationPicker.swift` et le « + » dans `Sources/MediaHubCulling/KeywordPanel.swift`. Citer `SelecteurMotsCles.isOpen` et `SelecteurMotsCles.query` dans `specs/036-mots-cles-inspecteur/data-model.md`. La recherche reste `KeywordListSearch`. Le sélecteur ne se ferme pas après un choix. Une aide discrète dit que l’ajout est enregistré dans Culling et pas encore dans les fichiers. Un mot-clé devenu commun change d’indication aussitôt. `CibleAjout.photoIDs` ne change pas si le filtre se réduit. `Sources/MediaHubCulling/Theme.swift` ne change pas

**Checkpoint**: Ajouter un mot-clé connu fonctionne. « Créer “…” » peut encore être absent.

---

## Phase 5: User Story 3 - Créer un mot-clé et l’associer (Priority: P1)

**Goal**: Sans résultat de recherche, créer le nom nettoyé et l’associer dans la même opération, ou réutiliser l’identité existante.

**Independent Test**: «  Reportage  » crée et associe. « reportage » n’ajoute pas un second mot-clé. Les espaces seuls ne proposent rien. « Lieux/Architecture » reste un seul nom. Une transaction en échec n’annonce pas de succès.

### Tests for User Story 3

- [X] T015 [US3] Étendre `Tests/CullingCoreTests/KeywordAssociationCatalogTests.swift` et `Tests/MediaHubCullingTests/KeywordAssociationModelTests.swift` : création atomique, réutilisation si `comparisonKey` existe, orthographe existante conservée, nom vide, caractères de chemin non découpés, échec sans ligne. *Preuve catalogue : `KeywordAssociationCatalogTests.testAssociationSurvivesRereadAndDoesNotTouchFilesOrOtherAgreements` (création, réutilisation, vide) ; `KeywordAssociationRulesTests.testNomSaisiCleanedAndComparisonKey` (caractères de chemin). Pas de fichier modèle dédié à la création.*

### Implementation for User Story 3

- [X] T016 [US3] Ajouter l’action « Créer “…” » dans `Sources/MediaHubCulling/KeywordAssociationPicker.swift` et la transaction dans `Sources/CullingCore/CatalogKeywordAssociation.swift`. Le libellé entre guillemets est `NomSaisi.cleaned`. S’il existe déjà, réutiliser `AssociationCulling.path_key` et `AssociationCulling.display_path` sans nouveau mot-clé. Citer ces champs dans `specs/036-mots-cles-inspecteur/data-model.md`

**Checkpoint**: Créer et ajouter un existant sont deux issues du même sélecteur.

---

## Phase 6: User Story 4 - Retrouver les ajouts sans modifier les fichiers (Priority: P1)

**Goal**: Redémarrage, filtre, collection intelligente et relecture retrouvent l’association. Les fichiers et les autorisations d’écriture ne bougent pas.

**Independent Test**: Fermer et rouvrir le catalogue temporaire, filtrer, actualiser un fichier qui ne contient plus le mot-clé ajouté : l’association reste, le mot-clé seulement lu part, l’empreinte du dossier est la même.

### Tests for User Story 4

- [ ] T017 [US4] Étendre `Tests/MediaHubCullingTests/KeywordAssociationModelTests.swift` : réouverture sur le même catalogue, filtre de grille, collection intelligente de la règle déjà livrée, relecture qui garde l’ajout et retire le mot-clé seulement lu, deux bibliothèques au même libellé sans mélange. S’appuyer sur les garanties de T003 pour l’empreinte et les choix d’écriture, sans les réécrire

### Implementation for User Story 4

- [X] T018 [US4] Brancher les observations de liste et de filtre déjà réunies par T006 dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, pour que le filtre courant et une collection intelligente lisent le même ensemble. Aucun appel d’écriture de note ou de décision dans `Sources/CullingMedia/` ni dans `Sources/MediaHubCulling/DirectFileWriteExecution.swift`

**Checkpoint**: US4 se vérifie sans repasser par le sélecteur si les lignes existent. Avec US2 et US3, le parcours complet tient.

---

## Phase 7: User Story 5 - Atteindre l’ajout dans un panneau étroit (Priority: P2)

**Goal**: Clavier, Échap, focus visible, noms longs, « + » et « +N » séparés.

**Independent Test**: Fenêtre hors écran 1 020 × 640. Tab dans l’ordre repliage, pastille ou « +N », « + ». Échap ferme et rend le focus au « + ». Un nom très long ne pousse pas « + » hors de la colonne.

### Tests for User Story 5

- [ ] T019 [US5] Étendre `Tests/MediaHubCullingTests/KeywordAssociationLayoutTests.swift` : ordre de focus, Échap, frappe qui reste dans la recherche, zones 28 × 28 pt, libellé long tronqué, colonne 340 pt, largeur minimale inchangée. Citer `specs/036-mots-cles-inspecteur/contracts/consultation.md` et `specs/036-mots-cles-inspecteur/contracts/selecteur.md`

### Implementation for User Story 5

- [ ] T020 [US5] Tenir ces libellés, le focus visible et Échap dans `Sources/MediaHubCulling/KeywordPanel.swift` et `Sources/MediaHubCulling/KeywordAssociationPicker.swift`. Une activation ne déclenche qu’un des deux contrôles « + » et « +N »

**Checkpoint**: US5 ne change pas les associations. Elle rend le geste de US2 et US3 atteignable au clavier.

---

## Phase 8: User Story 6 - Décider d’écrire les mots-clés (Priority: P1)

**Goal**: Un accord par bibliothèque, distinct des notes et des décisions, sur le signet d’écriture déjà là.

**Independent Test**: « Pas maintenant » n’écrit aucun fichier et ne change pas les deux autres accords. « Activer l’écriture » ne coche pas les notes ni les décisions. Le désactiver n’efface pas une association.

**Porte**: l’exception 2.10.0 est écrite. Cette phase peut commencer.

### Tests for User Story 6

- [X] T025 [US6] Écrire les tests qui échouent dans `Tests/CullingCoreTests/KeywordWriteGrantTests.swift` : `AccordMotsCles.enabled` nul, faux, puis vrai, sans modifier les colonnes des notes ni des décisions ; la désactivation ne retire pas une association. Citer `AccordMotsCles.enabled` dans `specs/036-mots-cles-inspecteur/data-model.md`

### Implementation for User Story 6

- [X] T026 [US6] Mémoriser l’accord dans `Sources/CullingCore/CatalogFileWrite.swift` par une migration qui se trie avant `v9`, et la modale « Enregistrer les mots-clés dans les photos ? » dans `Sources/MediaHubCulling/DecisionCommandBar.swift` et `Sources/MediaHubCulling/MediaHubCullingApp.swift`. Réutiliser le choix de dossier existant si le signet manque. Ne pas lancer d’écriture de fichier dans cette tâche.

**Checkpoint**: L’accord se relit après redémarrage. Aucun octet de photo n’a changé.

---

## Phase 9: User Story 7 - Écrire l’ajout dans un fichier compatible (Priority: P1)

**Goal**: Ajouter le mot-clé dans les champs admis, vérifier par relecture, rapprocher les changements externes, sans sidecar.

**Independent Test**: Copies temporaires. JPEG vide et JPEG déjà renseigné. Hiérarchie conservée. Format refusé intact. HEIC auxiliaire intact. Note et décision toujours présentes après l’écriture des mots-clés, et l’inverse. Conflit si un mot-clé vérifié disparaît ailleurs.

**Porte**: même exception 2.10.0. Un format n’est admis qu’après ses tests d’écriture et de préservation.

### Tests for User Story 7

- [X] T027 [P] [US7] Écrire les tests qui échouent des règles de rapprochement dans `Tests/CullingCoreTests/KeywordWriteReconcileTests.swift`. Citer `AccordFichier.pathKeys`, `AccordFichier.writtenKeys` et `SuiviMotCle.relation` dans `specs/036-mots-cles-inspecteur/data-model.md`. Couvrir l’ajout externe conservé, le mot-clé vérifié puis retiré non réintroduit, le préexistant retiré non réintroduit, et l’ajout jamais vérifié qui reste `pending`
- [X] T028 [P] [US7] Écrire les tests qui échouent dans `Tests/CullingMediaTests/KeywordFileWriteTests.swift` sur copies temporaires : `dc:subject` ajouté sans remplacer la liste, doublon de comparaison non réécrit, chemin hiérarchique ajouté seulement si le champ existe, nom avec `/` non découpé, IPTC non écrit, JPEG refusé et DNG intacts, sidecar non créé, pixels et note inchangés, restauration si la relecture ne confirme pas. Le contrat est `specs/036-mots-cles-inspecteur/contracts/ecriture-mots-cles.md`. Preuve : la suite du fichier, y compris ExifTool 13.36. Un JPEG à XMP étendu n’a pas de fixture propre ; la porte de structure est celle des notes.
- [X] T029 [P] [US7] Étendre `Tests/MediaHubCullingTests/KeywordAssociationModelTests.swift` : bilan de cible mixte, demande identique non relancée, désactivation qui arrête une écriture non engagée, redémarrage qui reprend `pending`, filtre et collection intelligente qui voient l’association même si le fichier a été refusé. *`KeywordAssociationModelTests.testMixedTargetSummaryKeepsAssociationsAndFindsRefusedPhoto` couvre le bilan mixte, le filtre, la collection intelligente et le relancement. Les autres critères restent dans `KeywordWriteActivationTests` (déjà exécutés).*

### Implementation for User Story 7

- [X] T030 [US7] Réaliser le rapprochement pur dans `Sources/CullingCore/KeywordWriteReconcile.swift` pour faire passer T027. Citer `AccordFichier.pathKeys`, `AccordFichier.writtenKeys`, `SuiviMotCle.relation` et `SuiviMotCle.failureReason` dans `specs/036-mots-cles-inspecteur/data-model.md`
- [X] T031 [US7] Écrire l’éditeur de champs dans `Sources/CullingMedia/KeywordFileWrite.swift`, en réutilisant les portes de structure de `Sources/CullingMedia/RatingFileWrite.swift` et `Sources/CullingMedia/HEICNoteWriter.swift` sans les faire éditer les mots-clés eux-mêmes. Passer par `FileActivitySerializer` dans `Sources/CullingMedia/FileWriteCoordination.swift`. Faire passer T028
- [X] T032 [US7] Enregistrer le suivi et brancher le bilan dans `Sources/CullingCore/CatalogKeywordAssociation.swift` et `Sources/MediaHubCulling/MediaHubCullingApp.swift`. Une pastille reste unique. Un `verified` n’est pas réécrit. Faire passer T029

**Checkpoint**: US7 ne retire pas US1 à US5. Un fichier refusé garde son association et son filtre.

---

## Phase 10: Polish

**Purpose**: Index des tests, passe complète, protection critique. Pas de nouvelle fonction.

- [X] T021 [P] Ajouter dans `Tests/README.md` les fichiers de tests de cette slice, y compris `KeywordWriteGrantTests`, `KeywordWriteReconcileTests` et `KeywordFileWriteTests` seulement une fois qu’ils existent, avec ce qu’ils vérifient, sans les présenter comme un essai dans la fenêtre
- [X] T022 Mettre à jour la ligne 036 de `specs/README.md` seulement après des tests ciblés verts : implémentée, non validée à la main. Ne pas y inscrire le parcours de `specs/036-mots-cles-inspecteur/quickstart.md` comme fait s’il ne l’est pas
- [X] T023 Exécuter les commandes de `specs/036-mots-cles-inspecteur/quickstart.md` : tests ciblés, puis une fois `swift build` et `swift test`. Ne pas relancer la passe complète sans nouvel échec
- [ ] T024 Mutation ciblée, sur une copie jetable du dépôt et pas sur le checkout de travail, avec restauration et SHA-256 : retirer l’annulation de transaction ou faire écrire le dossier de photos doit faire échouer `Tests/CullingCoreTests/KeywordAssociationCatalogTests.swift`. Pas d’autre mutation

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)** : rien avant.
- **Foundational (Phase 2)** : après T001. Bloque toutes les histoires.
- **US1 (Phase 3)** : après T006. Pas de dépendance envers US2.
- **US2 (Phase 4)** : après T006. Utilise l’affichage de US1 s’il est là ; le modèle se teste sans la disposition.
- **US3 (Phase 5)** : après T014, parce que l’action vit dans le sélecteur de US2.
- **US4 (Phase 6)** : après T006. Le parcours dans l’application suppose US2 pour créer les lignes à la main ; les tests peuvent écrire les lignes par le catalogue.
- **US5 (Phase 7)** : après T014.
- **US6 (Phase 8)** : après T006. L’exception 2.10.0 est en vigueur.
- **US7 (Phase 9)** : après US6 et T006.
- **Polish** : après les histoires livrées. T023 et T024 après toutes les histoires.

### User Story Dependencies

- **US1** : indépendante une fois le catalogue capable d’enregistrer une association.
- **US2** : indépendante de la création. Dépend de la table et du résumé si l’on veut voir les pastilles.
- **US3** : dépend du sélecteur de US2.
- **US4** : dépend de la réunion de T006, pas du sélecteur.
- **US5** : dépend du « + » de US2.
- **US6** : dépend de l’association de US2 ou de lignes préparées.
- **US7** : dépend de l’accord de US6.

### Within Each User Story

- Les tests d’une histoire échouent avant son implémentation.
- T002 et T003 en parallèle. T004 après T002. T005 après T003 et T004. T006 après T005.
- T007 et T008 en parallèle. T009 après T007. T010 après T008 et T009.
- T011 et T012 en parallèle. T013 après T011. T014 après T012 et T013.
- T015 avant T016. T017 avant T018. T019 avant T020.
- T025 avant T026. T027, T028 et T029 en parallèle. T030 après T027. T031 après T028 et T030. T032 après T029 et T031.

### Parallel Opportunities

- T002 ∥ T003
- T007 ∥ T008
- T011 ∥ T012
- US4 peut avancer dès T006, en parallèle de US1, tant que les fichiers de tests ne se croisent pas : US4 étend `KeywordAssociationModelTests.swift`, US1 la disposition.

---

## Parallel Example: User Story 1

```bash
# Deux fichiers de tests, ensemble :
Task: "T007 PresenceMotCle et LectureSelection dans Tests/CullingCoreTests/KeywordAssociationRulesTests.swift"
Task: "T008 disposition dans Tests/MediaHubCullingTests/KeywordAssociationLayoutTests.swift"
```

```bash
# Fondation, deux fichiers de tests, ensemble :
Task: "T002 règles dans Tests/CullingCoreTests/KeywordAssociationRulesTests.swift"
Task: "T003 catalogue dans Tests/CullingCoreTests/KeywordAssociationCatalogTests.swift"
```

---

## Implementation Strategy

### MVP First

1. Phase 1 et Phase 2.
2. US1, pour voir juste.
3. US2, pour ajouter un mot-clé connu à la cible capturée.
4. S’arrêter et lancer `swift test --filter KeywordAssociation`.
5. US3, puis US4, puis US5.
6. US6, puis US7. Un format ou une structure hors de la matrice vérifiée n’est pas annoncé comme écrit.

US1 seule se démontre avec des associations préparées. Le premier usage complet est US2.

### Incremental Delivery

Chaque histoire se teste sans les suivantes, sauf US3 et US5 qui s’ajoutent au sélecteur de US2. US4 se teste par le catalogue et le filtre même si le sélecteur est incomplet.

### Notes

- Ne pas committer, ne pas pousser, ne pas installer dans `/Applications`.
- Ne pas modifier `Theme.swift` ni les scripts.
- Une assertion de la slice 035 ne change que si elle interdit le nouveau libellé ou si elle fige la section Mots-clés sur la seule photo principale. Le dire dans le test, pas dans une baisse d’exigence.
- Format vérifié : chaque tâche a une case, un identifiant, un fichier, et une histoire seulement dans les phases US1 à US7. L’exception 2.10.0 lève la porte. Aucune tâche n’est cochée avant d’être faite.
