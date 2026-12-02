---
description: "Task list for the people-from-metadata slice"
---

# Tasks: Personnes issues des métadonnées

**Input**: Design documents from `/specs/006-people-from-metadata/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/lecture-personnes.md, contracts/personnes-affichage.md, quickstart.md

**Tests**: Demandés par la spec : essai ImageIO par format, extracteur (formes RDF, types de région, noms vides, régions non interprétables), consolidation et états, migration et schéma, écriture couplée aux mots-clés, relecture unique, persistance, nombres, portée exclusive, textes honnêtes, disposition. Sur données **synthétiques et temporaires** uniquement.

**Organization**: Tâches groupées par user story, **après un premier lot borné d'essai (T001 à T004)** qui lève l'hypothèse ImageIO. Pas de branche Git, pas d'intégration continue. **Commit** : un commit local dédié à la slice, créé **après** sa validation manuelle par l'utilisateur (constitution, « Méthode de travail ») ; builds, caches, catalogues et données personnelles n'y entrent pas (`.gitignore`) ; **aucun push**.

**Statut** : **préparé, non commencé.** Aucune tâche n'est faite. Aucun essai n'a été lancé.

**Périmètre rappelé** : lire des noms (et zones) dans trois formats XMP explicites, image et sidecar ; section « PERSONNES » ; vue exclusive d'une personne ; bloc « Personnes » de la photo ; états d'absence honnêtes ; provenance conservée ; actualisation et persistance. **Hors périmètre** : reconnaissance, regroupement automatique, renommage ou fusion, écriture de métadonnées, catalogue digiKam, Facet, dessin des zones, portraits, branche de mots-clés, règle de collection intelligente, recherche.

**Limites déclarées** : la lecture ImageIO des structures imbriquées est une **hypothèse** (H1) ; les formats embarqués pris en charge sont ceux de T004 ; les photos réelles de l'utilisateur ne contiennent pas forcément ces données (H6) ; les sérialisations des vrais outils sont inconnues (H3) ; un XMP embarqué corrompu ou étendu n'est pas détecté.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: user story concernée
- Chaque tâche cite un chemin de fichier

## Phase 1: Essai borné (aucun code de production)

**Purpose**: lever l'hypothèse H1 sur **données temporaires**, avant tout code d'application. Tout est jetable ou conservé comme **preuve consignée**, jamais présenté comme acquis avant d'être consigné.

- [x] T001 [P] (fait le 2026-12-02 ; URI confirmés par ExifTool, source secondaire, pas la spécification d'origine) Relire les URI d'espaces de noms et les noms de champs dans les spécifications publiques (régions MWG, régions Microsoft Photo, IPTC Extension `PersonInImage`) ; les consigner dans `contracts/lecture-personnes.md` en remplaçant les cibles « de mémoire » ; écrire dans `Tests/Support/PeopleFixtures.swift` les **paquets XMP de référence sous forme de texte** (`research.md`, section 3, étape 1) : MWG deux visages avec `AppliedToDimensions` et `Area` centre, MWG sans nom, MWG `Pet`, Microsoft avec et sans rectangle, `PersonInImage`, mélange, noms accentués, autre préfixe, **les quatre sérialisations RDF**. Si une spécification n'est pas consultable : le noter, ne livrer que ce qui est confirmé.
- [x] T002 (fait le 2026-12-02, `research.md` 3.1) Essai ImageIO **par format et par voie** (`Tests/CullingMediaTests/PeopleImageIOProbeTests.swift`, dossier temporaire supprimé ensuite) : pour JPEG (octets assemblés), TIFF, HEIC et PNG, (a) l'image avec XMP s'écrit-elle ? (b) `CGImageMetadataCopyTags` rend-il les structures ? (c) un accès par chemin ? (d) `CGImageMetadataCreateXMPData` conserve-t-il les régions ? ; `PersonInImage` lisible à plat ? Consigner le **tableau format × voie** dans `research.md`, section 3, avec « non essayé » partout où il n'y a pas eu d'essai.
- [x] T003 [P] (fait le 2026-12-02, `research.md` 3.2 ; `shouldProcessNamespaces = false` + table de préfixes, voir le constat) Essai jetable de `XMLParser` **par URI** sur les paquets de T001 : quatre sérialisations, autre préfixe, XML mal formé, `RegionList` vide (`Tests/CullingMediaTests/PeopleImageIOProbeTests.swift`, section séparée). Consigner le résultat dans `research.md`.
- [x] T004 **POINT D'ARRÊT : ATTEINT, en attente de relecture (issue B, `research.md` 3.3).** Présenter à l'utilisateur le tableau de T002 et l'issue **A, B ou C** (`research.md`, section 3). **A** ou **B** : consigner la liste des formats embarqués tenus pour acquis, continuer sans question. **C** : demander **une** décision (lecteur APP1 JPEG, ou sidecars seuls = 006a) ; défaut sans réponse : sidecars seuls. Mettre à jour spec (FR-001), plan et contrats de la liste retenue. **Ne rien coder de la lecture embarquée avant cette tâche.** *(levé le 2026-12-02 : périmètre embarqué confirmé par l'utilisateur avec ses précisions, `research.md` 3.3.)*

---

## Phase 2: Foundational (lecture, consolidation, catalogue)

**Purpose**: tout ce dont les quatre stories dépendent, sans interface.

### Tests (d'abord ; ils échouent avant l'implémentation)

- [x] T005 Compléter `Tests/Support/PeopleFixtures.swift` : fixtures P01 à P25 (`research.md`, section 8) avec leurs **attendus** (noms, provenances, états, avertissements), formats d'image selon T004 ; **figer les nombres** (Camille, Thomas, Sophie, Éloïse, Camille Durand) à partir des fixtures réelles et corriger `research.md`/`quickstart.md` si les prévisions étaient fausses. Aucune photo, aucun sidecar réel.
- [x] T006 [P] `Tests/CullingMediaTests/PeopleXMPExtractorTests.swift` : chaque schéma, les quatre sérialisations, autre préfixe (P23), `Pet` et types inconnus ignorés (P11), `Face` sans nom (P10), noms vides (P22), `regionsNotInterpreted` (P17) et **non** pour une liste vide, XML mal formé (aucune personne), borne de taille, zones centre et coin, nombres sans locale.
- [x] T007 [P] `Tests/CullingCoreTests/PeopleStateTests.swift` : consolidation (nettoyage, `name_key`, 200 caractères, pas de découpage sur `/` ni `|`, casse et espaces P12, accents, variantes P13), géométrie valide et invalide (P16, ε), orientation 6 et 8 sans conversion (P14, P15) ; `PhotoPeopleInfo.resolve` : chaque ligne du tableau d'états, y compris **aucune absence conclue** pour image illisible, GIF et WebP, sidecar illisible, régions non interprétées, et la réserve « lue » (`embeddedNotRead`).
- [x] T008 [P] `Tests/CullingCoreTests/PeopleCatalogTests.swift` : invariants D1 à D12 (migration, `CHECK`, cascade, cohérence `src_person_read` ⇔ `src_meta`, **transaction commune** avec échec simulé, `stale`, relecture unique, `clearKeywordIndex`, doublons P06 et P24, nombre == identifiants, octets de `cull_*` et des tables de mots-clés). **Audit** : lister chaque test existant qui appelle `writeKeywordRead` puis attend « plus rien à lire » ou compte les tables (`KeywordCatalogTests`, `CollectionCatalogTests`, `RelaunchTests`, `ManualCollectionCatalogTests`…) et les mettre à jour **avec la raison consignée**, jamais pour « faire passer ».
- [x] T009 [P] `Tests/CullingMediaTests/PeopleIndexerTests.swift` : indexeur réel sur les fixtures dans un dossier temporaire : états attendus pour P01 à P25 ; **un fichier n'est ouvert qu'une fois** (lecteur espion) ; relance : 0 fichier relu ; modification d'un sidecar : seule cette photo relue ; **empreinte du dossier inchangée** ; une photo lue par la 003 (sans personnes) est relue **une fois**.

### Implementation

- [x] T010 [P] `Sources/CullingCore/Person.swift` : types, `PeopleConsolidator`, `PhotoPeopleInfo.resolve`, `LibraryPerson`, `PeopleReadLimits` (pur, aucune base, aucun fichier).
- [x] T011 [P] `Sources/CullingMedia/PeopleXMPExtractor.swift` : extracteur pur par URI (`XMLParser` sans traitement d'espaces de noms, préfixes résolus par l'extracteur : `research.md` 3.2) (`contracts/lecture-personnes.md`, section 3).
- [x] T012 `Sources/CullingMedia/PeopleImagePacket.swift` et `MetadataReader.swift` : la voie **décidée à T004** ; nouvelles exigences du protocole `KeywordMetadataReading` **avec implémentation par défaut** (les doubles existants continuent de compiler) ; `MetadataReader` rend mots-clés **et** personnes par **une** ouverture. *(fait le 2026-12-02 : la voie d'image est dans `MetadataReader.readImageWithPeople` ; pas de fichier `PeopleImagePacket.swift` séparé, inutile.)*
- [x] T013 `Sources/CullingCore/CatalogPeople.swift` et `Catalog.swift` : migration `v6-src-person`, écriture, requêtes et observations (`people`, `photoIDs(withPerson:)`, `personInfo`, limites), `CHECK`.
- [x] T014 `Sources/CullingCore/CatalogKeywords.swift`, `KeywordReading.swift`, `Sources/CullingMedia/KeywordIndexer.swift` : `PhotoKeywordRead.people`, écriture dans la transaction de `writeKeywordRead`, `clearKeywordIndex`, condition de relecture, `readPhoto`.
- [x] T015 **POINT D'ARRÊT.** Suite complète verte (**les 486 tests existants inclus**), sans régression ; rapporter les tests existants modifiés (T008) avec leur raison ; aucun fichier de photo écrit. Ne pas passer à l'interface avant. *(fait le 2026-12-02 ; arrêt **non observé séparément** : remplacé par l'arrêt unique « pour ma validation finale » demandé par l'utilisateur le 2026-12-02.)*

**Checkpoint**: lire, ranger et relire les personnes fonctionne sans interface ; les tests le prouvent sur les fixtures.

---

## Phase 3: User Story 1 - Retrouver les photos d'une personne (Priority: P1) 🎯 MVP

**Goal**: la section « PERSONNES » et la vue d'une personne.

**Independent Test**: sur les fixtures, la section montre cinq lignes avec les nombres de T005 ; cliquer « Camille » montre ses photos, nombre = barre = grille ; relancer : mêmes nombres, 0 relecture.

### Tests for User Story 1

- [x] T016 [P] [US1] `Tests/MediaHubCullingTests/PeopleModelTests.swift` : liste et nombres après lecture ; `selectPerson` ; barre ; quitter rend toute la bibliothèque (piège `clearKeywordFilter`) ; sélection conservée ; nombre provisoire puis définitif ; relance sans relecture ; 8 lignes et dépliant ; états vides (« Lecture des fichiers… », « Aucune personne inscrite dans les fichiers. », limite) ; échec du catalogue : message non modal, grille inchangée.
- [x] T017 [P] [US1] `Tests/MediaHubCullingTests/PeopleGridTests.swift` : flèches et `P` actifs après un clic sur une ligne et sur « Quitter la personne » ; avance automatique sur la grille de la vue ; décisions écrites comme partout.

### Implementation for User Story 1

- [x] T018 [US1] `Sources/MediaHubCulling/MediaHubCullingApp.swift` : état (`people`, limites, dépliant, `activePersonKey`, `personPhotoIDs`), observations, `selectPerson`, `leaveActiveScope`, `recomputeDisplayedPhotos`, `clearKeywordFilter`, remise à zéro commune de la portée, changement de bibliothèque.
- [x] T019 [P] [US1] `Sources/MediaHubCulling/PeopleSection.swift` : `PeopleText` (purs), section, ligne (avatar neutre), états, limite, dépliant, étiquettes VoiceOver, **sans menu contextuel**.
- [x] T020 [US1] `Sources/MediaHubCulling/KeywordFilterBar.swift` et `LibraryWindow.swift` : barre « Personne : … », ordre de la barre latérale, câblage.
- [x] T021 [P] [US1] `Tests/MediaHubCullingTests/PeopleLayoutTests.swift` : vraie `LibraryWindow` hors écran, taille minimale, trois colonnes, 41 personnes de noms longs, dépliant, barre.
- [x] T022 **POINT D'ARRÊT.** US1 vérifiée hors écran ; rien n'est lancé, aucune touche système ; rapporter l'état avant d'écrire le bloc. *(fait le 2026-12-02 ; arrêt **non observé séparément** : remplacé par l'arrêt unique « pour ma validation finale » demandé par l'utilisateur le 2026-12-02.)*

**Checkpoint**: on retrouve les photos d'une personne, on quitte la vue, on relance, sans reconnaissance et sans écriture de fichier.

---

## Phase 4: User Story 2 - Voir les noms lus et leur provenance (Priority: P2)

**Goal**: le bloc « Personnes » du panneau de droite et les états d'absence.

**Independent Test**: pour P01 à P25, le bloc montre les noms, provenances, natures et états attendus ; aucune lecture ratée ne dit « Aucune personne inscrite ».

### Tests for User Story 2

- [x] T023 [P] [US2] Étendre `PeopleModelTests.swift` : texte du bloc pour **chaque** fixture (P01 à P25) ; P09 (« Camille » mot-clé : « Aucune personne inscrite » + mot-clé intact) ; P10 (visage sans nom) ; P17, P19, P20, P25 (jamais « Aucune personne inscrite ») ; pendant la lecture : « pas encore lues » ; clic sur un nom ouvre la vue.

### Implementation for User Story 2

- [x] T024 [US2] `MediaHubCullingApp.swift` : `selectedPhotoPeople` observé pour la photo sélectionnée (comme `observeKeywordInfo`), `selectPerson` depuis le bloc, clavier rendu.
- [x] T025 [P] [US2] `Sources/MediaHubCulling/PersonPanel.swift` : bloc, lignes provenance et nature, visages sans nom, zones invalides, avertissements, noms-boutons.
- [x] T026 [US2] `LibraryWindow.swift` / `PhotoPreview.swift` : bloc après « Mots-clés » ; test de disposition du bloc (photo à 41 noms, largeur étroite) dans `PeopleLayoutTests.swift`.

**Checkpoint**: chaque photo dit pourquoi elle est, ou n'est pas, dans une personne.

---

## Phase 5: User Story 3 - Prudence sur les noms (Priority: P3)

**Goal**: la parole de l'interface ne promet pas ce que la lecture ne fait pas.

**Independent Test**: les textes purs ne contiennent aucun mot de reconnaissance ou d'identité ; la mention « noms inscrits dans les fichiers » et la réserve GIF et WebP sont présentes.

- [x] T027 [P] [US3] Tests textuels dans `PeopleModelTests.swift` : aucun texte de la section, de la barre, du bloc, des avertissements ni des étiquettes d'accessibilité ne contient « reconnu », « identifi », « même personne », « visage reconnu » ; l'infobulle d'en-tête et le texte de la barre portent la mention ; le cas « Camille » + « camille » + « CAMILLE » donne **une** ligne ; « Camille » et « Camille Durand » deux ; « Éloïse » ≠ « Eloise ».
- [x] T028 [US3] `PeopleSection.swift`, `PersonPanel.swift`, `KeywordFilterBar.swift` : infobulle et aide de la section, texte d'accessibilité de la barre, étiquettes ; ajuster aux tests de T027.

**Checkpoint**: aucune ligne ne prétend être un individu identifié.

---

## Phase 6: User Story 4 - Actualisation, bibliothèque, portée (Priority: P4)

**Goal**: la vue reste vraie quand les fichiers, la bibliothèque ou la portée changent.

**Independent Test**: modifier un fichier et un sidecar, actualiser : nombres à jour, seuls ces fichiers relus ; dernier nom retiré : la vue reste ; toutes les transitions de portée : un seul état.

- [x] T029 [P] [US4] `PeopleModelTests.swift` : actualisation (nom ajouté dans un sidecar, retiré de l'image), personne qui disparaît avec vue ouverte (message, 0, « Quitter ») puis ligne retirée après sortie, **toutes les transitions** personne ↔ filtre ↔ collection intelligente ↔ collection manuelle ↔ bibliothèque ↔ autre bibliothèque (**un seul état de portée**), dossier inaccessible (personnes conservées), photo disparue qui quitte la vue, mise à jour depuis un catalogue de la 005 (relecture **unique**, texte de progression, décisions et collections octet pour octet).
- [x] T030 [US4] `MediaHubCullingApp.swift` : suivi des nombres et de la vue après actualisation, message « Aucune photo de la bibliothèque ne porte plus ce nom. », texte de progression « Lecture des mots-clés et des personnes… ».
- [x] T031 [US4] `MediaHubCullingApp.swift` : tous les points d'entrée de portée passent par la routine commune ; corriger toute transition incohérente révélée par T029.
- [x] T032 [US4] Vérifier, sur un catalogue de la 005 reconstruit par le test, que la **première** lecture après la migration relit chaque photo une fois et que la **seconde** n'en relit aucune ; consigner le résultat (sans mesure de durée à grande échelle).

**Checkpoint**: la vue reste simple, cohérente et vraie.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [x] T033 `Scripts/demo-library.sh` et `Tests/CullingMediaTests/PeopleFixtureExportTests.swift` : `--people [dossier]` et `--people-refresh` (une fois), mêmes garde-fous que `--vanish` (dossier temporaire créé par le script, marqueur, deux changements nommés, refus d'un dossier non vide, d'un lien symbolique, d'un dossier hors temporaire). Le script **ne touche à aucun autre dossier**. Essai de génération par l'agent uniquement dans un dossier temporaire jetable. *(fait le 2026-12-02 : `PeopleFixtureExportTests` (génération, sautée sans variable d'environnement) et `PeopleDemoFixturesTests` (6 tests de refus) ; les deux changements sont `nom-complet.jpg` réécrit sans personne et `sans-metadonnees.jpg.xmp` ajouté ; essai du script par l'agent dans un dossier temporaire jetable, supprimé ensuite.)*
- [x] T034 [P] `Tests/README.md` : les nouvelles suites, leur objet, l'essai T002, ce qu'elles ne prouvent pas.
- [x] T035 **Contrôle par mutation** (sur copies, restauration vérifiée, comme en 005) : par exemple retirer le contrôle de l'URI, accepter un mot-clé comme personne, conclure « aucune personne » sur régions non interprétées, compter deux fois une photo, ne pas effacer les personnes à la reconstruction, omettre la personne dans `clearKeywordFilter`, perdre le `stale`, ne pas ranger les personnes dans la transaction. Consigner ce qui est détecté et ce qui ne l'est pas. *(fait le 2026-12-02 : 16 mutations, toutes détectées après ajout de deux tests ; voir `verification.md`, section 3.)*
- [x] T036 Passe complète `swift test` ; **reconstruire** la copie isolée (`CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`), **sans** l'installer dans `/Applications`, **sans** la lancer ; relancer l'essai du script de démonstration dans un dossier temporaire jetable. *(fait le 2026-12-02 : `swift test` 606 tests, 5 sautés par construction, 0 échec ; `swift build` ; copie isolée reconstruite, ni installée ni lancée ; script rejoué dans un dossier temporaire jetable.)*
- [x] T037 `verification.md` : ce que prouvent les tests (**séparé** de tout essai manuel), tableau H1 → V consigné, ce qui n'est pas prouvé, aucune capacité présentée comme acquise sans fixture.
- [x] T038 Finaliser `quickstart.md` (nombres figés à T005, gestes comptés) et la checklist manuelle courte.
- [x] T039 **À faire par l'utilisateur** : exécuter `quickstart.md` sur le dossier préparé par `Scripts/demo-library.sh --people`, sur la copie isolée ; **jamais** sur une bibliothèque réelle ni sur les applications installées. Ses résultats sont consignés **comme siens**, séparément des tests. *(fait le 2026-12-02 par l'utilisateur : cinq contrôles réussis, consignés comme **siens** dans `verification.md`, section 3 bis ; l'actualisation n'a pas été essayée.)*
- [x] T040 Après T039 seulement : mettre à jour `specs/README.md`, `README.md`, `docs/README.md`, `Status` de `spec.md` et `quickstart.md` ; consigner les écarts avec l'étude (`research.md`, section 11) dans `docs/` **si** l'utilisateur valide ; créer le commit local dédié ; **aucun push**. *(fait le 2026-12-02 : statuts, README, `docs/`, commit local dédié ; aucun push.)*

---

## Dependencies & Execution Order

### Phase Dependencies

- **Essai (Phase 1)** : d'abord ; T004 conditionne T012 et les formats de T005.
- **Foundational (Phase 2)** : après T004 ; bloque toutes les stories.
- **US1** : après T015. **US2** : après T015 (indépendante d'US1 pour ses tests, mais partage `AppModel` : après T018). **US3** : après T019 et T025. **US4** : après T018 et T024.
- **Polish** : après les stories retenues ; T040 après T039.

### User Story Dependencies

- US1 : aucune autre story. US2 : s'appuie sur `selectPerson` (T018). US3 : sur les textes de US1 et US2. US4 : sur US1.

### Within Each User Story

- Tests avant implémentation ; les tests échouent d'abord.
- Types purs avant catalogue ; catalogue avant modèle ; modèle avant vues.

### Parallel Opportunities

- T001 et T003 ; T006 à T009 ; T010 et T011 ; T016 et T017 ; T019 et T021 ; T034.
- Les tâches qui touchent `MediaHubCullingApp.swift` (T018, T024, T030, T031) sont **séquentielles**.

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Essai T001 à T004 ; **arrêt**.
2. Fondations T005 à T015 ; **arrêt**.
3. US1 T016 à T022 ; **arrêt** : on retrouve les photos d'une personne.

### Incremental Delivery

1. + US2 (le bloc et les états d'absence).
2. + US3 (la parole prudente).
3. + US4 (actualisation, portée).
4. Clôture, essai de l'utilisateur, commit.

### Coupes possibles (si l'essai ou la charge l'exigent)

Dans l'ordre : dépliant « Toutes les personnes » ; noms cliquables du bloc ; géométrie stockée ; `PersonInImage` ; **006a** (sidecars seuls) si l'issue de T002 est C sans lecteur APP1.

---

## Notes

- Aucune tâche ne lit une vraie bibliothèque, une vraie image, un vrai sidecar, ni le catalogue digiKam.
- Aucune touche système n'est émise ; aucune installation dans `/Applications` ; aucun projet voisin n'est ouvert ; aucun push.
- Les tests existants ne sont modifiés que **justifiés** (T008) : la liste et les raisons sont dans `verification.md`, section 4.
- T002 et T003 produisent des **constats**, pas des fonctionnalités : leur résultat est consigné dans `research.md` même s'il est défavorable.
- T004, T015 et T022 sont des points d'arrêt ; T039 est faite par l'utilisateur.
