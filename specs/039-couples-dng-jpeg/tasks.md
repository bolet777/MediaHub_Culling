---
description: "Tâches des couples DNG+JPEG"
---

# Tasks: Couples DNG+JPEG

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [quickstart.md](quickstart.md)

**Prerequisites**: plan.md, spec.md. Cases cochées le 2026-12-07 après `swift test` et `swift build`. Pas de commit.

**Tests**: demandés par FR-017 et SC-009. Les écrire pour qu’ils échouent avant le code qu’ils couvrent. Dossiers et catalogues temporaires seulement. Un JPEG renommé `.dng` ne prouve pas un DNG d’appareil.

**Organization**: une phase par histoire. Pas de commit tant que la personne n’a pas validé la slice. Pas d’installation, pas de push, scripts inchangés.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

**Purpose**: Nommer le DNG sans ouvrir l’écriture.

- [X] T001 Ajouter `dng` à `SupportedFormats` dans `Sources/CullingCore/Photo.swift` et le cas `FileFormat.dng` dans `Sources/CullingCore/FilterCriteria.swift`. Étendre `Tests/CullingCoreTests/FilterCriteriaTests.swift` : `dng` et `DNG` valent `FileFormat.dng`, `cr2` reste nul. Les champs contraints sont `Photo.fileExtension` et `FileFormat.dng` dans [data-model.md](data-model.md). Ne pas modifier `Sources/CullingMedia/RatingFileWrite.swift`, `Sources/CullingMedia/KeywordFileWrite.swift` ni `Sources/CullingCore/PickLabel.swift`.

---

## Phase 2: Foundational

**Purpose**: Règles, sidecar et table. Bloque les histoires.

**Checkpoint**: un `.dng` peut être une ligne ; un couple n’est pas encore une entrée de grille.

- [X] T002 [P] Écrire les tests qui échouent dans `Tests/CullingCoreTests/CapturePairRulesTests.swift` : un JPEG et un DNG de même dossier et de même nom ; deux JPEG ; deux DNG ; dossiers différents ; instant, série et identifiant contradictoires ; champ absent ; heure de fichier absente des entrées. Le contrat est [contracts/regroupement.md](contracts/regroupement.md).
- [X] T003 Faire passer T002 dans `Sources/CullingCore/CapturePair.swift`. Les champs contraints sont `CaptureFacts.instant`, `CaptureFacts.serial`, `CaptureFacts.uniqueID` et `CaptureFacts.tolerance` dans [data-model.md](data-model.md). `CaptureFacts.tolerance` reste 2 secondes, contradiction seulement si l’écart est strictement supérieur.
- [X] T004 [P] Ajouter les tests qui échouent dans `Tests/CullingMediaTests/SidecarMatchingTests.swift` : `nom.xmp` reste au JPEG quand l’autre photo est le DNG du couple ; il n’est pas une source du DNG ; trois photos de même nom restent ambiguës ; `nom.ext.xmp` ne change pas.
- [X] T005 Faire passer T004 dans `Sources/CullingMedia/SidecarMatching.swift`, sans créer ni réécrire de fichier.
- [X] T006 [P] Écrire les tests qui échouent dans `Tests/CullingCoreTests/CapturePairCatalogTests.swift` : insertion `dng` acceptée, identifiants et `sqlite_sequence` conservés, `v9-src-root-hidden` toujours dernier, suppression d’une photo qui met son lien à nul sans effacer l’autre photo ni sa décision, refus d’une seconde ligne de même bibliothèque, dossier et nom.
- [X] T007 Faire passer T006 par la migration `v19-dng-couple` dans `Sources/CullingCore/Catalog.swift` et `Sources/CullingCore/CatalogCapturePair.swift`, contrôle de clés `.deferred`. Dans `Tests/CullingCoreTests/PeriodIndexTests.swift`, le compte de migrations passe de 18 à 19 parce que la règle change ; `identifiers.last` reste `v9-src-root-hidden`. Les champs contraints sont `Couple.libraryId`, `Couple.folderKey`, `Couple.stemKey`, `Couple.jpegAssetId`, `Couple.dngAssetId` et `Couple.separated` dans [data-model.md](data-model.md).

---

## Phase 3: User Story 1 - Voir le DNG (Priority: P1)

**Goal**: Chaque DNG est une photo, y compris s’il est illisible.

**Independent Test**: Quatre fichiers temporaires (couple, DNG seul, JPEG d’un autre dossier) sont quatre photos. Un DNG illisible reste listé. Un `.cr2` reste ignoré. Le dossier ne change pas.

- [X] T008 [US1] Écrire les tests qui échouent dans `Tests/CullingMediaTests/DNGDiscoveryTests.swift` et retirer seulement `a.dng` de la liste rejetée de `testRejectsRawSidecarsHiddenFilesAndOtherExtensions` dans `Tests/CullingMediaTests/DiscoveryTests.swift`. Couvrir la casse, le DNG seul, le JPEG d’un autre dossier, l’état illisible, l’empreinte du dossier et le `.cr2` encore absent. Le champ contraint est `Photo.state` dans [data-model.md](data-model.md) : un DNG illisible reste `unreadable`, il n’est pas écarté.
- [X] T009 [US1] Laisser `Sources/CullingMedia/Discovery.swift` suivre `SupportedFormats`, sans seconde liste. Remplacer dans `Sources/MediaHubCulling/LibraryWindow.swift` la phrase qui refuse tout RAW, pour dire que le DNG est accepté et que les autres RAW ne le sont pas. Assert cette phrase dans `Tests/MediaHubCullingTests/LibraryEmptyCopyTests.swift`.

---

## Phase 4: User Story 2 - Une prise de vue, une entrée (Priority: P1)

**Goal**: Un couple éligible est une entrée « DNG + JPG ». Le compteur distingue prises de vue et fichiers.

**Independent Test**: Le couple valide donne une ligne de relation et une entrée. L’ambiguïté, l’autre dossier et la contradiction n’en donnent pas. Dix fichiers seuls et un couple annoncent 11 prises de vue et 12 fichiers.

- [X] T010 [P] [US2] Écrire les tests qui échouent dans `Tests/CullingMediaTests/CapturePairRefreshTests.swift` : couple valide, `.jpeg`, ambiguïté, autre dossier, veto par faits injectés, `Couple.separated` déjà à 1 qui ne se remet pas à 0, aucune copie de note. Lecture de `DateTimeOriginal` seulement sur un JPEG synthétique annoté, dans `Tests/CullingMediaTests/CaptureMetadataTests.swift`, avec la limite « pas un DNG d’appareil » dans le commentaire du test.
- [X] T011 [US2] Faire passer T010 : `Sources/CullingMedia/CaptureMetadata.swift` ne s’ouvre que pour un candidat ; le rafraîchissement suit une découverte complète dans `Sources/CullingMedia/Discovery.swift`, pas une découverte annulée ni un dossier suspect. Aucune écriture dans le dossier.
- [X] T012 [P] [US2] Écrire les tests qui échouent dans `Tests/MediaHubCullingTests/CapturePairPublicationTests.swift` : une entrée au lieu de deux, badge « DNG + JPG », compteur « 11 prises de vue · 12 fichiers », pas de badge sur un fichier seul, tri décroissant = inverse des entrées.
- [X] T013 [US2] Faire passer T012 dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, `Sources/MediaHubCulling/PhotoGrid.swift` et `Sources/MediaHubCulling/FilterBar.swift`. Le champ contraint est `BrowseEntry.kind` dans [data-model.md](data-model.md).

---

## Phase 5: User Story 3 - Consulter le JPEG ou le DNG (Priority: P2)

**Goal**: Le format consulté est dit. Un DNG illisible n’emprunte pas le JPEG. La sélection ne change pas de prise.

**Independent Test**: « Voir le DNG » puis « Voir le JPEG » gardent la même entrée. L’échec de décodage n’affiche pas le JPEG voisin.

- [X] T014 [US3] Écrire les tests qui échouent dans `Tests/MediaHubCullingTests/CapturePairConsultationTests.swift` : libellés JPEG et DNG, identité d’entrée stable, DNG illisible sans substitution, « Afficher séparément » et « Revenir au regroupement ».
- [X] T015 [US3] Faire passer T014 dans `Sources/MediaHubCulling/PhotoPreview.swift`, et faire suivre le fichier consulté par la vue agrandie et la comparaison déjà branchées sur la photo courante. Les champs contraints sont `BrowseEntry.consulted` et `BrowseEntry.identity` dans [data-model.md](data-model.md). Pas de `CIRAWFilter`.

---

## Phase 6: User Story 4 - Agir sur les fichiers vraiment visés (Priority: P2)

**Goal**: Le couple vise les deux membres une fois. Un filtre qui en écarte un ne le modifie pas.

**Independent Test**: Décisions déjà différentes, toujours visibles au regroupement. Filtre JPEG : la décision ne change pas le DNG. ⌘A sur 3 couples et 4 fichiers seuls vise 10 fichiers.

- [X] T016 [US4] Écrire les tests qui échouent dans `Tests/MediaHubCullingTests/CapturePairTargetTests.swift` et `Tests/CullingCoreTests/CapturePairTargetRulesTests.swift` : cible du couple, filtre qui isole un membre, filtre qui garde les deux, affichage séparé, unicité de ⌘A, valeur nouvelle sur les deux, aucune copie au regroupement. Couvrir les trois transitions de sélection : regroupement (un membre sélectionné devient l’entrée JPEG, le DNG n’est pas une seconde entrée), séparation (les deux entrées, principale JPEG), filtre qui ne garde qu’un membre (l’exclu quitte la sélection et la cible, aucune photo de remplacement). « Voir le JPEG » et « Voir le DNG » ne changent pas la cible.
- [X] T017 [US4] Faire passer T016 dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` et le compte de `Sources/MediaHubCulling/GroupActionPanel.swift`. Le champ contraint est `ActionTarget.photoIDs` dans [data-model.md](data-model.md).

---

## Phase 7: User Story 5 - Écrire le JPEG, laisser le DNG dans Culling (Priority: P2)

**Goal**: Le bilan nomme chaque membre. Le DNG reste octet pour octet, sans sidecar.

**Independent Test**: Une note sur le couple écrit le JPEG selon les règles actuelles. Le texte est « JPEG écrit · DNG : dans Culling uniquement ». L’empreinte du DNG est identique. `KeywordFileWriteTests` refuse toujours `a.dng`.

- [X] T018 [US5] Écrire les tests qui échouent dans `Tests/CullingMediaTests/CapturePairWriteTests.swift` et `Tests/MediaHubCullingTests/CapturePairWriteReportTests.swift` : octets du DNG, aucun sidecar nouveau, regroupement sans écriture, bilan par membre, JPEG refusé qui reste local. Ne pas affaiblir `Tests/CullingMediaTests/KeywordFileWriteTests.swift`.
- [X] T019 [US5] Faire passer T018 en réutilisant les chemins d’écriture existants pour le seul JPEG. Le champ contraint est `WriteOutcome.members` dans [data-model.md](data-model.md). Le contrat est [contracts/ecriture.md](contracts/ecriture.md).

---

## Phase 8: User Story 6 - Garder le reste du parcours (Priority: P3)

**Goal**: L’autre membre garde ses données. Collections, tri, bibliothèque et relance restent cohérents.

**Independent Test**: Note du JPEG intacte quand le DNG arrive, puis quand il disparaît. « Afficher séparément » survit à un nouveau modèle. Le glisser ajoute les deux fichiers sans doublon.

- [X] T020 [US6] Écrire les tests qui échouent dans `Tests/MediaHubCullingTests/CapturePairLifecycleTests.swift` : arrivée tardive, disparition, indisponibilité, collection d’un seul membre, dépôt du couple, tri, autre bibliothèque, recréation du modèle.
- [X] T021 [US6] Faire passer T020 dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` et le dépôt déjà livré (`Sources/MediaHubCulling/` glisser vers collection). Le champ contraint est `Couple.separated` dans [data-model.md](data-model.md). Les confirmations existantes nomment les fichiers visés ; aucune commande de suppression de fichier n’est ajoutée.

---

## Phase 9: Polish

**Purpose**: Index des tests et passe finale, sans installation.

- [X] T022 Ajouter dans `Tests/README.md` une ligne pour les suites de cette slice, en disant que les fixtures synthétiques ne prouvent pas un DNG d’appareil. Ne pas modifier `Scripts/`.
- [X] T023 Lancer une fois `swift test` et `swift build`. Écrire `specs/039-couples-dng-jpeg/verification.md` seulement à ce moment, en séparant tests, essai de [quickstart.md](quickstart.md) et copies de vrais DNG. Ne pas lancer `Scripts/install-app.sh`.

---

## Dependencies & Execution Order

### Phase Dependencies

- T001 avant T006 et T008.
- T002 avant T003. T004 avant T005. T006 avant T007.
- T003, T005 et T007 avant T011.
- T007 et T001 avant T008.
- US1 (T008, T009) avant la publication US2 : sans DNG en catalogue, l’entrée n’a rien à regrouper.
- US2 (T010 à T013) avant US3, US4 et US5, qui s’appuient sur l’entrée.
- US6 après US2. T020 peut être écrit dès T007 ; T021 après T013 et T017.
- T022 et T023 après les histoires retenues.

### User Story Dependencies

- **US1** : après T001 et T007. Pas d’autre histoire.
- **US2** : après US1, T003, T005 et T007.
- **US3** : après T013.
- **US4** : après T013. Le test T016 peut être écrit dès T003 pour la règle pure.
- **US5** : après T017 pour le geste groupé. Le test d’octets T018 ne dépend pas de l’inspecteur.
- **US6** : après T013 et T017 pour le dépôt et la cible. La persistance de `Couple.separated` se teste dès T007.

### Within Each User Story

- Le test de l’histoire est écrit pour échouer, puis l’implémentation le fait passer.
- Ne pas affaiblir `KeywordFileWriteTests` ni les assertions `identifiers.last == v9-src-root-hidden`.

### Parallel Opportunities

- T002, T004 et T006 s’écrivent en parallèle.
- T003, T005 et T007 se font en parallèle une fois leur test écrit : fichiers distincts.
- T010 et T012 s’écrivent en parallèle après T007.
- T014, T016 et T018 s’écrivent en parallèle après T013.
- `PhotoGrid.swift` et `MediaHubCullingApp.swift` se touchent dans plusieurs histoires : les implémentations T013, T015, T017 et T021 restent en série sur ces fichiers.

---

## Parallel Example: User Story 2

```text
T007 terminé
  T010 : rafraîchissement et métadonnées, tests média
  T012 : compteur et badge, tests d’application
puis T011, puis T013
```

## Implementation Strategy

### MVP

T001 à T013. Le DNG est visible, le couple éligible est une entrée, le compteur dit les deux nombres. La consultation DNG, les filtres et l’écriture restent ceux d’un fichier seul tant que US3 à US5 ne sont pas faits : le montrer comme un jalon, pas comme la slice finie.

### Incrément

1. Extension, règles, table (T001–T007).
2. DNG listé (T008–T009).
3. Entrée et badge (T010–T013).
4. Consultation (T014–T015).
5. Cibles et filtres (T016–T017).
6. Bilan d’écriture et octets (T018–T019).
7. Collections, disparition, relance (T020–T021).
8. Index et une passe (T022–T023). L’essai de quickstart.md et les vrais DNG restent à la personne.

## Notes

- 23 tâches. Setup : 1. Fondation : 6. US1 : 2. US2 : 4. US3 : 2. US4 : 2. US5 : 2. US6 : 2. Polish : 2.
- `[P]` seulement si le fichier n’est pas déjà tenu par une tâche inachevée.
- Aucune tâche n’installe l’application, ne modifie `Scripts/`, ni n’ouvre un dossier personnel.
