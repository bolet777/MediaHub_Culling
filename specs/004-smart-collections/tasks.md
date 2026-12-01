---
description: "Task list for the smart keyword collections slice"
---

# Tasks: Collections intelligentes par mot-clé

**Input**: Design documents from `/specs/004-smart-collections/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/collections-barre-laterale.md, contracts/regle-collection.md, quickstart.md

**Tests**: Demandés par la spec : migration et schéma, noms, règle (reconnue ou non), compteur égal au filtre, suppression sans effet sur décisions et photos, collection égale au filtre, état actif, persistance, suivi des fichiers, nombres provisoires, échec du catalogue, disposition, clavier, empreinte du dossier. Les tests XCTest précèdent le code qu'ils couvrent et doivent échouer avant l'implémentation. Ils n'utilisent que des dossiers, fixtures et catalogues temporaires et n'émettent aucune touche système. L'essai de la fenêtre reste `quickstart.md`, **court**, fait par l'utilisateur.

**Organization**: Tâches groupées par user story. Pas de branche Git, pas d'intégration continue. **Commit** : un commit local dédié à la slice, créé **après** sa validation manuelle par l'utilisateur (constitution, « Méthode de travail ») ; builds, caches, catalogues et données personnelles exclus ; aucun push sans demande explicite.

**Statut** (2026-12-01) : **slice close : T001 à T030 faites.** Code livré, 397 tests automatisés verts (2 sautés par construction), copie isolée reconstruite ; **cinq contrôles manuels réalisés par l'utilisateur le 2026-12-01 et réussis** (ajout du dossier, création à 8 photos, réouverture avec navigation et `P`, relance, renommage puis suppression sans perte), **séparément** des tests ; **l'essai facultatif d'actualisation 8 → 7 n'a pas été fait à la main** ; voir [`verification.md`](verification.md). Commit local dédié, aucun push.

**Périmètre rappelé** : enregistrer un filtre par mot-clé comme collection intelligente de la bibliothèque affichée ; la montrer dans la barre latérale (nom, règle, nombre) ; l'afficher en un clic (même contenu que le filtre) ; la faire suivre l'indexation et l'actualisation ; la renommer et la supprimer sans toucher aux photos ni aux décisions ; la conserver au relancement. **Hors périmètre** : collections manuelles (slice suivante), constructeur de règles, règles combinées ou autres champs, collections entre bibliothèques, imbriquées, personnes, IA, écriture de métadonnées.

**Limite d'identité** : l'identité d'une photo reste son chemin ; une collection intelligente ne référence aucune photo et n'aggrave donc rien. Les collections manuelles (slice suivante) devront la traiter.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: user story concernée
- Chaque tâche cite un chemin de fichier

## Phase 1: Setup

**Purpose**: Base de départ et hypothèses d'interface

- [X] T001 Noter la base de comparaison : 331 tests, 0 échec, 2 sautés, au commit de la slice 003 (relancer `swift test` seulement si l'arbre a changé depuis). *Fait : base reprise de la slice 003 ; la passe complète finale compte 397 tests, soit +66.*
- [X] T002 [P] Lever les hypothèses d'interface de `research.md`, section 7, par un essai hors écran jetable (aucune touche système) : une `.sheet` avec champ de texte, un `contextMenu` et un `confirmationDialog` dans la hiérarchie `NavigationSplitView` existante sous macOS 14 : le focus va au champ, le clavier de la grille n'est pas volé, la taille minimale de la fenêtre ne change pas. Consigner le résultat dans `research.md`, section 7 ; si un élément ne tient pas, choisir l'alternative documentée **avant** T012. *Fait : tout tient (feuille et confirmation attachées, champ focalisé, saisie sans raccourci de tri, taille minimale inchangée) ; le rendu réel n'est pas constaté.*
- [X] T003 [P] Vérifier par un test de caractérisation qu'une observation unique « liste et nombres » ne republie que quand une liste ou un nombre change (`removeDuplicates`), y compris pendant qu'une lecture écrit des photos (indexeur de la slice 003). Consigner le résultat dans `research.md`, section 5. *Fait : `testTheObservationPublishesOnlyWhenTheListOrACountChanges…`.*

---

## Phase 2: Foundational

**Purpose**: La table, les types purs et l'API du catalogue, communs à toutes les stories

**⚠️ CRITICAL**: Aucune user story ne commence avant cette phase

### Tests

- [X] T004 [P] Écrire `Tests/CullingCoreTests/CollectionCatalogTests.swift` et mettre à jour `Tests/CullingCoreTests/RelaunchTests.swift` (liste des tables : + `cull_collection`) — échouent d'abord : migration `v4` idempotente et **seule** table ajoutée, SQL de `v1` à `v3` identique ; création, renommage, suppression ; nom : espaces de bord, NFC, casse, accents conservés, vide, 81 caractères, doublon refusé **sans rien écrire**, casse de son propre nom permise, deux créations de noms équivalents (l'index unique tranche) ; règle : aller-retour, encodage canonique, reconnue ou non (autre version, autre champ, plusieurs règles, `descendants` faux, valeur vide) ; règle non reconnue conservée octet pour octet, renommable, supprimable, sans nombre ; liste par bibliothèque (jamais celle d'une autre) ; nombre égal à `photoIDs(...).count` pour chaque mot-clé des fixtures, descendants compris ; observation qui ne publie que les changements ; **supprimer ne touche ni `cull_decision`, ni `src_asset`, ni les tables de mots-clés (lignes comparées à l'octet près)** ; `library_id` sans clé étrangère ; **effacer l'index des mots-clés d'une bibliothèque puis actualiser laisse ses collections intactes** (elles ne sont pas recalculables)

### Implementation

- [X] T005 Créer `Sources/CullingCore/Collection.swift` : `PhotoCollection`, `CollectionRule` (encodage canonique, reconnaissance de la version 1, `pathKey` calculé par `KeywordNormalization`), `CollectionName` (normalisation, clé, validation). Aucun accès base ni fichier
- [X] T006 Ajouter à `Sources/CullingCore/Catalog.swift` la migration `v4-cull-collection` (table, `UNIQUE (library_id, name_key)`, `CHECK`, index) **sans** toucher à `v1` à `v3`, `upsertPhotos`, `removePhotos`, `setDecision` ; créer `Sources/CullingCore/CatalogCollections.swift` : création, renommage, suppression (une transaction chacune), liste par bibliothèque, observation unique de la liste avec les nombres (`COUNT` de la requête du filtre), erreurs typées (nom pris, nom invalide, introuvable). Aucune écriture dans `src_` ni `cull_decision`
- [X] T007 Point d'arrêt : lancer ciblés `CollectionCatalogTests`, `RelaunchTests`, `KeywordCatalogTests` ; vérifier par `git diff` que `v1` à `v3`, `upsertPhotos`, `removePhotos`, `setDecision`, `SupportedFormats` n'ont pas bougé

**Checkpoint**: le catalogue sait ranger, lister, compter et supprimer des collections, sans interface.

---

## Phase 3: User Story 1 - Enregistrer « Architecture » et la retrouver (Priority: P1) 🎯 MVP

**Goal**: du filtre actif à une ligne de barre latérale, un clic qui l'affiche, la persistance.

**Independent Test**: fixtures ; filtre « Lieux › Architecture » ; enregistrer ; retirer le filtre ; cliquer la collection : mêmes 8 photos ; relancer : la collection est là.

### Tests for User Story 1

- [X] T008 [P] [US1] Écrire `Tests/MediaHubCullingTests/CollectionModelTests.swift` (échouent d'abord) : `canSaveCollection` (filtre actif seulement, pas dans une collection) ; nom proposé = dernier composant ; création : ligne avec nom, règle en clair, nombre 8, collection active, barre « Collection : Architecture · 8 photos sur 29 » ; nom pris ou vide : refusé, rien créé, message ; annulation sans effet ; échec du catalogue (déclencheur SQLite réversible) : message non modal, rien de fait à moitié, grille et décisions inchangées ; sélectionner une collection = **mêmes photos, même ordre, même nombre** que le filtre, clavier rendu à la grille ; quitter la collection, retrait du filtre, clic sur la bibliothèque : bibliothèque entière, sélection conservée si visible ; un autre mot-clé : filtre ordinaire, `activeCollectionID` effacé, collection inchangée ; changement de bibliothèque : collections de l'autre non montrées, plus de collection active, feuille fermée ; **persistance** : nouveau modèle sur le même catalogue (mêmes collections, 0 fichier relu) ; empreinte du dossier inchangée
- [X] T009 [P] [US1] Étendre `Tests/MediaHubCullingTests/KeywordGridTests.swift` : grille réelle d'une collection = grille du filtre (photos, ordre, sélection, flèches, touches, avance automatique) ; sélection sortie des résultats vidée sans autre choix
- [X] T010 [P] [US1] Écrire `Tests/MediaHubCullingTests/CollectionLayoutTests.swift` : vraie `LibraryWindow` (cadre 1020 × 640 minimum, thème sombre, même montage que `KeywordLayoutTests`) : taille minimale (640), trois colonnes, grille qui défile, bouton « Ajouter un dossier » visible, avec section vide, section garnie (nombreuses collections), noms et règles très longs, feuille de création ouverte, barre « Collection : … »

### Implementation for User Story 1

- [X] T011 [US1] Ajouter à `AppModel` (`MediaHubCullingApp.swift`) : `collections`, `activeCollectionID`, observation démarrée et arrêtée avec la bibliothèque, `canSaveCollection`, `createCollectionFromFilter(name:)`, `selectCollection(id:)` (appelle `applyKeywordFilter`), `leaveCollection()` ; `applyKeywordFilter` appelé ailleurs, `clearKeywordFilter` et le changement de bibliothèque effacent `activeCollectionID` ; erreurs par `keywordError`. Ne pas modifier le comportement du filtre
- [X] T012 [US1] Créer `Sources/MediaHubCulling/CollectionSidebar.swift` : textes purs (`CollectionText`), section « COLLECTIONS INTELLIGENTES », lignes (`lineLimit(1)`, aucun `fixedSize` vertical), ligne d'aide quand il n'y en a pas, feuille de nom pré-remplie avec message d'erreur et focus du champ, libellés d'accessibilité
- [X] T013 [US1] Adapter `Sources/MediaHubCulling/KeywordFilterBar.swift` : « Enregistrer comme collection… » quand `canSaveCollection` ; « Collection : nom · n photos sur N » et « Quitter la collection » quand une collection est active ; annonce vocale
- [X] T014 [US1] Intégrer dans `Sources/MediaHubCulling/LibraryWindow.swift` : la section sous les bibliothèques ; un clic sur la bibliothèque affichée appelle `leaveCollection()` ; la feuille ; vérifier que la garde du clavier de la grille tient pendant la feuille
- [X] T015 [US1] Point d'arrêt : ciblés `CollectionModelTests`, `KeywordGridTests`, `CollectionLayoutTests`, `KeywordLayoutTests`, `KeywordFilterTests`, `DecisionSelectionTests`

**Checkpoint**: on enregistre « Architecture », on la retrouve en un clic et après relancement. Essayable seul.

---

## Phase 4: User Story 2 - La collection suit les fichiers (Priority: P2)

**Goal**: le contenu et le nombre suivent l'indexation et l'actualisation ; les états limites sont honnêtes.

**Independent Test**: collection « Architecture » (8) ; `mutateForRefresh` ; ⌘R : 7 photos attendues, décisions identiques.

### Tests for User Story 2

- [X] T016 [P] [US2] Étendre `CollectionModelTests` : après `mutateForRefresh` et actualisation, 8 → 7 avec les photos attendues et la collection active suivie ; photo qui entre (sidecar ajouté) ; sélection sortie des résultats vidée sans autre choix ; décisions identiques à l'octet près ; **nombre provisoire** pendant une lecture (indexeur scripté suspendu) puis définitif ; collection à 0 photo qui reste, avec le message de grille vide, jamais supprimée ; règle non reconnue : « Règle non reconnue », pas de nombre, pas cliquable pour afficher ; bibliothèque absente : collections et nombres du catalogue, sans erreur ; descendants (règle sur « Lieux ») ; mention de résultat potentiellement incomplet (IPTC) dans la barre

### Implementation for User Story 2

- [X] T017 [US2] Ajouter l'état provisoire des nombres (`discovery` ou `keywordIndexing` en cours), l'affichage « Règle non reconnue » et le message de collection vide ; vérifier que l'observation des nombres suit la bibliothèque affichée et se réinitialise à son changement ; aucun travail lourd sur le thread principal
- [X] T018 [US2] Point d'arrêt : ciblés `CollectionModelTests`, `KeywordRefreshModelTests`, `KeywordRefreshTests`, `KeywordFilterTests`

**Checkpoint**: la collection suit les fichiers sans autre geste que ⌘R.

---

## Phase 5: User Story 3 - Renommer et supprimer (Priority: P3)

**Goal**: gérer ses collections sans toucher aux photos ni aux décisions.

**Independent Test**: fixtures avec décisions ; renommer puis supprimer : 29 photos, décisions identiques à l'octet près, dossier identique.

### Tests for User Story 3

- [X] T019 [P] [US3] Étendre `CollectionModelTests` : renommer (nouveau nom persistant au relancement, même règle et mêmes photos, doublon et vide refusés avec message et ancien nom conservé, casse de son propre nom permise) ; supprimer : demande de confirmation d'abord (rien de supprimé avant), annulation sans effet, confirmation supprime ; supprimer la collection active : bibliothèque entière, sélection conservée si visible ; **octets identiques** de `cull_decision`, `src_asset` et des tables de mots-clés, 29 photos présentes, empreinte du dossier identique ; recréer le même filtre redonne le même résultat ; échec du catalogue : message non modal, rien de fait à moitié

### Implementation for User Story 3

- [X] T020 [US3] Ajouter à `AppModel` `renameCollection(id:to:)`, la demande de suppression en attente et `deleteCollection(id:)` ; dans `CollectionSidebar.swift`, `contextMenu` (Renommer…, Supprimer…), la feuille de renommage (même feuille que la création), le `confirmationDialog`, les actions d'accessibilité équivalentes
- [X] T021 [US3] Point d'arrêt : ciblés `CollectionModelTests`, `CollectionCatalogTests`, `CollectionLayoutTests`, `DecisionDiscoveryTests`, `RelaunchTests`

**Checkpoint**: les trois stories fonctionnent ensemble sur des données temporaires.

---

## Phase 6: Polish

**Purpose**: Démonstration, documentation, vérification, validation, clôture honnête

- [X] T022 [P] Créer `Scripts/demo-library.sh` (mince) : crée un dossier **neuf** (`mktemp -d` sous le dossier temporaire du système), appelle l'export de fixtures existant (`KeywordFixtureExportTests`), affiche le chemin et le copie dans le presse-papiers ; `--mutate <dossier>` appelle la modification existante ; refuse un dossier qui n'est pas un export intact (garde des tests) ; n'écrit nulle part ailleurs, ne connaît aucune bibliothèque réelle. L'essayer **une fois** sur un dossier jetable créé puis supprimé. *Fait, avec écarts assumés : le dossier se donne en argument (défaut `/tmp/culling-demo-collections`, accepté sous `/tmp` ou `$TMPDIR` seulement) au lieu de `mktemp -d` ; pas de copie dans le presse-papiers ; l'option est `--refresh` ; refus d'un dossier non vide, d'un lien symbolique, d'un dossier hors temporaire ; ne supprime jamais rien. Voir `verification.md`, section 2.*
- [X] T023 [P] Mettre à jour `Tests/README.md` : nouveaux fichiers de test, ce qu'ils vérifient, ce qu'ils ne couvrent pas (rendu de la section, de la feuille et du menu, vrai clic droit, VoiceOver, performances, comportement réel de la feuille)
- [X] T024 Lancer `swift test` en entier et `swift build`, comparer avec la base de T001 (331 tests toujours verts, nouveaux tests verts), vérifier qu'aucun test n'ouvre une bibliothèque réelle ni n'écrit hors d'un dossier temporaire ; **contrôle par mutation** : désactiver tour à tour l'unicité des noms, la requête commune du compteur et l'effacement de `activeCollectionID`, constater l'échec des tests concernés, restaurer. *Fait : 397 tests verts ; trois mutations (plus une de disposition) détectées, tout restauré ; voir `verification.md`, section 2.*
- [X] T025 Reconstruire la copie de développement isolée (`CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`) sans l'installer ni la lancer dans `/Applications`. *Fait (construction seulement).*
- [X] T026 Créer `specs/004-smart-collections/verification.md` : fonctionnalités implémentées ; contrôles automatisés exécutés ; essais manuels de l'utilisateur ; essais restant à faire ; critères de réussite avec preuve et limite ; limites ouvertes (rendu, VoiceOver, performances, identité)
- [X] T027 Faire exécuter `quickstart.md` par l'utilisateur (huit gestes, dossier préparé par T022), puis consigner ses résultats dans `verification.md` **comme siens**. L'agent n'émet aucune touche système et ne présente pas cet essai comme fait tant que l'utilisateur ne l'a pas rapporté *Fait par l'utilisateur le 2026-12-01 : cinq contrôles réussis (ajout du dossier, création à 8 photos, réouverture avec navigation et `P`, relance, renommage puis suppression sans perte de photos ni de décisions), consignés dans `verification.md`, section 3, comme siens. Le geste 8 (actualisation 8 → 7) n'a pas été fait à la main.*
- [X] T028 Mettre à jour `specs/README.md`, `README.md`, `docs/README.md` et `Status` de `spec.md` avec le statut de la slice, une fois T024 et T027 faits (ou l'acceptation explicite de l'utilisateur, consignée comme telle). *Fait pour l'état actuel : « slice close : implémentée, 397 tests, cinq contrôles manuels de l'utilisateur » dans `spec.md`, `specs/README.md`, `README.md`, `docs/README.md`, `Tests/README.md`, `quickstart.md` ; relevés après l'essai de l'utilisateur (voir T027) : slice close.*
- [X] T029 Relire `spec.md`, `plan.md`, `contracts/` et `quickstart.md` contre le code livré ; corriger les écarts dans les documents ou signaler le code ; vérifier qu'aucun texte ne présente un test hors écran comme une validation manuelle. *Fait : écarts corrigés dans les documents (forme canonique du JSON, bouton d'enregistrement sur sa ligne, API du modèle, `--refresh`, script) ; aucun texte ne présente un test comme une validation manuelle.*
- [X] T030 Créer le **commit local dédié** à la slice (code, tests, spécifications, documentation), après T027 ou l'acceptation explicite de l'utilisateur ; inspecter le diff ; exclure builds, caches, catalogues et données personnelles ; **aucun push** *Fait le 2026-12-01 après l'accord de l'utilisateur ; aucun push.*

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: démarrage immédiat ; T002 avant T012
- **Foundational (Phase 2)**: dépend de Setup, bloque toutes les stories
- **User Stories (Phase 3 à 5)**: dépendent de Foundational. Ordre P1 → P2 → P3
- **Polish**: dépend des stories retenues ; T030 après T027

### User Story Dependencies

- **US1**: après Foundational. Livre la création, l'affichage et la persistance
- **US2**: s'appuie sur US1 (collection active, observation des nombres)
- **US3**: s'appuie sur US1 (feuille de nom, ligne de la barre latérale)
- Les stories se retirent dans l'ordre inverse sans casser les précédentes

### Within Each User Story

- Les tests échouent avant l'implémentation
- Le catalogue précède le modèle, le modèle précède l'interface
- T005 avant T006 ; T011 avant T012 à T014

### Parallel Opportunities

- T002 et T003 en parallèle de T001
- T004 en parallèle de T005 (tests écrits avant le code)
- T008, T009 et T010 en parallèle
- T022 et T023 en parallèle

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 et Phase 2
2. Phase 3
3. Arrêter et essayer les gestes 1 à 5 de `quickstart.md`
4. Ne pas poursuivre si la disposition de la fenêtre change, si la collection ne montre pas exactement les photos du filtre, ou si une décision est touchée

### Incremental Delivery

1. US1 : enregistrer et retrouver « Architecture »
2. US2 : suivre les fichiers
3. US3 : renommer et supprimer
4. Polish : démonstration, vérification, essai court de l'utilisateur, commit

---

## Notes

- [P] = fichiers distincts, sans attente mutuelle
- Ne pas ouvrir de bibliothèque, d'image, de sidecar ou de catalogue réels ; ne pas lancer d'application installée ; ne pas installer dans `/Applications`
- Ne jamais émettre de touches système synthétiques ; les tests de clavier livrent leurs événements à un premier répondeur de fenêtre hors écran
- Ne rien écrire dans un dossier de photos : ni mot-clé, ni sidecar, ni fichier annexe
- Ne pas modifier `upsertPhotos`, `removePhotos`, `cull_decision`, les tables `src_` ni la liste de formats
- Aucun `.fixedSize(horizontal: false, vertical: true)` sur un texte de largeur flexible (régression de la slice 003)
- Les collections **manuelles** forment la slice suivante ; les limites des slices 001 à 003 (performances, identité durable, rendu, VoiceOver) ne sont pas traitées ici
