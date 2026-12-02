---
description: "Task list for the manual collections slice"
---

# Tasks: Collections manuelles

**Input**: Design documents from `/specs/005-manual-collections/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/collections-manuelles.md, contracts/appartenance-et-identite.md, quickstart.md

**Tests**: Demandés par la spec : migration et schéma, appartenances (ajout, doublon, plusieurs collections, retrait, autre bibliothèque, collection intelligente), persistance, suppression d'une collection, **identité et disparitions** (photo supprimée, fichier recréé au même chemin, renommé, réécrit en place, dossier inaccessible, découverte interrompue), oubli des introuvables, nombre égal à la grille, vue exclusive, sélection après retrait, création atomique, échec du catalogue, disposition, clavier, décisions et fichiers inchangés. Les tests XCTest précèdent le code qu'ils couvrent et doivent échouer avant l'implémentation. Ils n'utilisent que des dossiers, fixtures et catalogues temporaires et n'émettent aucune touche système. L'essai de la fenêtre reste `quickstart.md`, **court**, fait par l'utilisateur.

**Organization**: Tâches groupées par user story. Pas de branche Git, pas d'intégration continue. **Commit** : un commit local dédié à la slice, créé **après** sa validation manuelle par l'utilisateur (constitution, « Méthode de travail ») ; builds, caches, catalogues et données personnelles exclus ; aucun push sans demande explicite.

**Statut** (2026-12-01) : **close.** T001 à T038 faites. **T037** : l'utilisateur a réalisé et rapporté **réussis** sept contrôles manuels le 2026-12-01 (création et ajout de trois photos, clavier après le menu, ouverture et sortie, retrait avec voisine, persistance après relance, renommage, suppression sans perte), consignés dans `verification.md` **comme les siens**, séparément des tests ; **le scénario facultatif des fichiers disparus (`--vanish`, geste 9) n'a pas été essayé à la main** (réserve conservée). **T038** : documents mis à jour, commit local dédié créé, aucun push.

**Périmètre rappelé** : créer une collection manuelle (vide, ou depuis une photo) ; l'afficher dans une section « COLLECTIONS » ; ajouter la photo sélectionnée (une à la fois), la retirer ; renommer et supprimer avec confirmation ; compteur exact et persistance ; une photo dans plusieurs collections, jamais deux fois dans la même ; une bibliothèque par collection ; **identité** : appartenance par identifiant interne (jamais réutilisé après suppression : un fichier recréé n'hérite de rien ; un fichier remplacé sur place garde identité et appartenances, limite déclarée), aucun rapprochement automatique, membres disparus conservés, signalés, oubliables. **Hors périmètre** : sélection multiple, glisser-déposer, ordre manuel, imbrication, collections entre bibliothèques, raccourcis d'ajout, rapprochement des déplacements et renommages (identité durable), règles combinées, personnes, IA, écriture de métadonnées.

**Limite d'identité** : l'identité d'une photo reste son chemin (slices 001 à 004). Cette slice ne la change pas, **ne la présente pas comme résolue** et déclare ses limites (`contracts/appartenance-et-identite.md`, I4, I5, I7, I8).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: user story concernée
- Chaque tâche cite un chemin de fichier

## Phase 1: Setup

**Purpose**: Base de départ et hypothèses d'interface, de cascade et de portée

- [X] T001 Noter la base de comparaison : 397 tests, 0 échec, 2 sautés, au commit `415eb5c` (slice 004) ; relancer `swift test` seulement si l'arbre a changé depuis
- [X] T002 [P] Lever l'hypothèse d'interface de `research.md`, section 4, par un essai hors écran jetable (aucune touche système) dans `Tests/MediaHubCullingTests/ManualCollectionLayoutTests.swift` : un `Menu` SwiftUI (entrées, entrée cochée inactive, séparateur, « Nouvelle collection… ») dans le panneau de droite de la hiérarchie `NavigationSplitView` existante : le clavier de la grille n'est pas volé, la taille minimale de la fenêtre ne change pas. Consigner le résultat dans `research.md`, section 4 ; si cela ne tient pas, choisir l'alternative documentée (bouton ouvrant une feuille de choix) **avant** T015
- [X] T003 [P] Vérifier par des tests de caractérisation dans `Tests/CullingCoreTests/ManualCollectionCatalogTests.swift` : (a) `foreignKeysEnabled` rend la cascade `cull_member` effective ; (b) une observation unique « liste, nombres, introuvables » ne republie que quand l'un d'eux change (`removeDuplicates`), y compris pendant qu'une lecture écrit des photos. Consigner dans `research.md`, section 3
- [X] T004 [P] Vérifier par un test de caractérisation dans `Tests/MediaHubCullingTests/ManualCollectionModelTests.swift` le piège de `research.md`, section 5 : aujourd'hui `clearKeywordFilter()` rend la main sans recalculer quand `keywordFilter == nil` ; consigner dans `research.md`, section 5, ce qu'il faut changer (refactorer en `leaveActiveScope()`, T013)

---

## Phase 2: Foundational

**Purpose**: La table, les types et l'API du catalogue, communs à toutes les stories

**⚠️ CRITICAL**: Aucune user story ne commence avant cette phase

### Tests

- [X] T005 [P] Écrire `Tests/CullingCoreTests/ManualCollectionCatalogTests.swift` et mettre à jour `Tests/CullingCoreTests/RelaunchTests.swift` (liste des tables : + `cull_member`) — échouent d'abord : migration `v5` idempotente et **seule** table ajoutée, SQL de `v1` à `v4` identique ; `cull_member` : colonnes et contraintes de `data-model.md` (clé primaire, clé étrangère en cascade sur `collection_id` seulement, **aucune** clé étrangère sur `asset_id`, index) ; création d'une collection manuelle vide et **avec photo en une transaction** (échec : aucune collection vide) ; nom : mêmes règles que la 004, unicité **entre manuelles et intelligentes**, casse de son propre nom permise ; ajout : un membre, **deux ajouts = un seul membre, date et `rel_path` d'origine conservés**, ajouts concurrents, plusieurs collections pour une photo ; refus sans rien écrire : collection intelligente (`notManual`), photo d'une autre bibliothèque, photo ou collection introuvable ; retrait (`removed` / `notAMember`) sans autre écriture ; **suppression d'une collection : ses membres et ceux-là seuls disparaissent ; `cull_decision`, `src_asset`, tables de mots-clés identiques à l'octet près ; membres des autres collections intacts** ; `renameCollection` et `deleteCollection` valables pour les deux types ; listes séparées (manuelles ≠ intelligentes), jamais celles d'une autre bibliothèque ; nombre == `photoIDs(inCollection:).count`, ordre de la bibliothèque ; **identité** : I2 réécrit en place (`upsertPhotos` : même `asset_id`, reste membre), I3 supprimé (`removePhotos` : introuvable, conservé, non compté, `rel_path` lisible), **I4 recréé au même chemin : nouvel `asset_id`, dans aucune collection, ancien introuvable**, I5 renommé (vraie découverte : ancien introuvable, nouveau hors collection), I6 bibliothèque `missing` et `inaccessible` (photos `unavailable` : membres comptés, aucun introuvable), I9 découverte interrompue (aucun introuvable) ; oubli : seuls les introuvables de la collection ; **effacer l'index des mots-clés laisse collections et membres** ; observations qui ne publient que les changements

### Implementation

- [X] T006 Étendre `Sources/CullingCore/Collection.swift` : `MemberAddResult`, `MemberRemoveResult`, `ManualCollectionSummary` (collection, `presentCount`, `missingCount`), `MissingMember`, cas de `CollectionError` (`notManual`, `photoNotFound`, `photoInOtherLibrary`). Aucun accès base ni fichier ; `CollectionName` inchangé
- [X] T007 Ajouter la migration `v5-cull-member` (`Sources/CullingCore/Catalog.swift`, **sans** toucher à `v1` à `v4`, `upsertPhotos`, `removePhotos`, `setDecision`, `renameCollection`, `deleteCollection`) et créer `Sources/CullingCore/CatalogMembers.swift` : `createManualCollection(libraryID:name:addingPhotoID:)`, `addPhoto(_:toCollection:)` (garde de collection manuelle, de photo et de bibliothèque dans la transaction, `INSERT OR IGNORE`), `removePhoto(_:fromCollection:)`, `forgetMissingMembers(inCollection:)`, `photoIDs(inCollection:)` (**une seule** requête partagée avec le nombre), `missingMembers(inCollection:)`, `manualCollectionSummaries(inLibrary:)`. Aucune écriture dans `src_` ni `cull_decision`
- [X] T008 Dans `Sources/CullingCore/CatalogMembers.swift` : `observeManualCollections(inLibrary:onChange:)`, `observeMemberPhotoIDs(inCollection:onChange:)`, `observeCollectionIDs(containingPhoto:inLibrary:onChange:)`, chacune avec `removeDuplicates`, publiée sur le thread principal
- [X] T009 Point d'arrêt : lancer ciblés `ManualCollectionCatalogTests`, `CollectionCatalogTests`, `RelaunchTests`, `KeywordCatalogTests`, `DecisionTests` ; vérifier par `git diff` que `v1` à `v4`, `upsertPhotos`, `removePhotos`, `setDecision`, `renameCollection`, `deleteCollection`, `SupportedFormats` n'ont pas bougé

**Checkpoint**: le catalogue sait ranger, retirer, compter, signaler les disparus et supprimer des collections manuelles, sans interface.

---

## Phase 3: User Story 1 - Ranger une photo dans « À imprimer » et la retrouver (Priority: P1) 🎯 MVP

**Goal**: de la photo sélectionnée à une ligne de barre latérale, un clic qui l'affiche, la persistance.

**Independent Test**: fixtures ; créer « À imprimer » depuis une photo, y ajouter deux autres photos, cliquer la ligne : trois photos, nombre 3 ; relancer : même collection, mêmes photos.

### Tests for User Story 1

- [X] T010 [P] [US1] Écrire `Tests/MediaHubCullingTests/ManualCollectionModelTests.swift` (échouent d'abord) : « Nouvelle collection… » depuis une photo crée et ajoute **en une fois** ; la collection créée n'est **pas** affichée d'office ; création vide par « + » (0 photo) ; nom vide, trop long, déjà pris (manuelle **ou** intelligente) : feuille ouverte, message, rien créé ni ajouté ; annulation sans effet ; photo capturée à l'ouverture de la feuille ; ajout d'une photo à une collection (une seule, pas de doublon, entrée cochée inactive) ; `membershipCollectionIDs` suit la sélection (jamais celles d'une autre photo) ; menu : jamais de collection intelligente ni d'une autre bibliothèque ; sélectionner une collection : mêmes photos que le catalogue, ordre de la bibliothèque, sélection hors collection vidée sans autre choix, clavier rendu à la grille ; **vue exclusive** : tous les passages entre bibliothèque, filtre, collection intelligente et collection manuelle (invariant `memberPhotoIDs`), quitter, clic sur la bibliothèque, « Retirer le filtre », changement de bibliothèque ; **quitter une manuelle rend toute la bibliothèque** (piège T004) ; échec du catalogue (déclencheur SQLite réversible) : message non modal, rien de fait à moitié, **aucune collection vide laissée**, grille et décisions inchangées ; **persistance** : nouveau modèle sur le même catalogue (mêmes collections, membres, nombres, 0 fichier relu) ; décisions inchangées ; empreinte du dossier inchangée ; lettres = texte pendant la feuille
- [X] T011 [P] [US1] Écrire `Tests/MediaHubCullingTests/ManualCollectionGridTests.swift` : grille réelle d'une collection (fenêtre hors écran) : photos, ordre, sélection, flèches bornées, `P` `R` `X` `U`, avance automatique sur **la grille de la collection**, pastilles de décision ; nombre de la ligne == nombre de la barre == photos de la grille (SC-005) ; collection vide : grille vide explicative
- [X] T012 [P] [US1] Écrire `Tests/MediaHubCullingTests/ManualCollectionLayoutTests.swift` : vraie `LibraryWindow` (cadre 1020 × 640 minimum, thème sombre, même montage que `CollectionLayoutTests`) : taille minimale (640), trois colonnes, grille qui défile, bouton « Ajouter un dossier » visible, avec section vide, 41 collections aux noms très longs, **photo dans 41 collections**, feuille ouverte, barre « Collection : … », menu d'ajout ouvert (T002)

### Implementation for User Story 1

- [X] T013 [US1] Ajouter à `AppModel` (`Sources/MediaHubCulling/MediaHubCullingApp.swift`) : `manualCollections`, `memberPhotoIDs`, `membershipCollectionIDs`, observations démarrées et arrêtées avec la bibliothèque et la sélection, `recomputeDisplayedPhotos` généralisé (filtre, membres, bibliothèque), `leaveActiveScope()` (refactor de `clearKeywordFilter`, piège T004), exclusivité avec `applyFilter` et `selectCollection`, `beginCreatingManualCollection(addingSelectedPhoto:)` (mode `.createManual`), `submitCollectionDraft()` étendu, `addSelectedPhoto(toCollection:)`, `selectManualCollection(id:)` ; erreurs par `keywordError` ; `requestGridFocus()` après chaque commande sans feuille. **Ne pas modifier le comportement** du filtre, des décisions ni des collections intelligentes
- [X] T014 [P] [US1] Créer `Sources/MediaHubCulling/ManualCollectionSection.swift` : textes purs (`ManualCollectionText`), section « COLLECTIONS » avec bouton « + », lignes (`lineLimit(1)`, aucun `fixedSize` vertical), ligne d'aide, libellés d'accessibilité
- [X] T015 [P] [US1] Créer `Sources/MediaHubCulling/CollectionMembershipPanel.swift` : bloc « Collections » (lignes, « Dans aucune collection. », `Menu` d'ajout avec entrées cochées inactives et « Nouvelle collection… »), libellés d'accessibilité
- [X] T016 [US1] Insérer le bloc dans `Sources/MediaHubCulling/PhotoPreview.swift` entre `DecisionPanel` et `KeywordPanel` ; absent sans photo sélectionnée
- [X] T017 [US1] Étendre `Sources/MediaHubCulling/CollectionSidebar.swift` : mode manuel de la feuille de nom (titre « Nouvelle collection », pas de règle, champ vide et focalisé), textes de refus inchangés
- [X] T018 [US1] Adapter `Sources/MediaHubCulling/KeywordFilterBar.swift` : barre « Collection : nom · n photos sur N » et « Quitter la collection » pour une collection manuelle ; grille vide explicative ; annonce vocale
- [X] T019 [US1] Intégrer dans `Sources/MediaHubCulling/LibraryWindow.swift` : la section au-dessus des collections intelligentes ; un clic sur la bibliothèque affichée quitte la collection ; la feuille partagée ; vérifier la garde du clavier de la grille pendant la feuille. Point d'arrêt : ciblés `ManualCollectionModelTests`, `ManualCollectionGridTests`, `ManualCollectionLayoutTests`, `CollectionModelTests`, `KeywordGridTests`, `DecisionSelectionTests`, `KeywordLayoutTests`

**Checkpoint**: on crée « À imprimer » depuis une photo, on y range d'autres photos, on la retrouve en un clic et après relancement. Essayable seul.

---

## Phase 4: User Story 2 - Retirer une photo ; plusieurs collections (Priority: P2)

**Goal**: retirer sans toucher au fichier ni à la décision ; la sélection reste utile.

**Independent Test**: décisions enregistrées ; une photo dans deux collections, retirée d'une : elle reste dans l'autre ; décision, fichier et lignes de décision identiques.

### Tests for User Story 2

- [X] T020 [P] [US2] Étendre `ManualCollectionModelTests` et `ManualCollectionGridTests` (échouent d'abord) : retrait par le bloc et par la barre ; photo dans deux collections, retirée d'une ; **sélection après retrait de la photo courante d'une collection affichée : suivante, sinon précédente, sinon aucune** (dernière photo, seule photo), aperçu qui suit, clavier rendu à la grille, **aucune décision écrite**, option d'avance **non** appliquée ; retrait depuis une autre vue : sélection et vue inchangées ; échec d'écriture : rien ne bouge ; dernière photo retirée : collection à 0 conservée, grille vide explicative ; retrait puis nouvel ajout (réversible, sans confirmation) ; **décisions identiques à l'octet près**, fichier et mots-clés inchangés ; ajout d'une photo déjà membre (autre chemin d'appel) : sans effet ; photo qui sort sans geste (actualisation) : sélection vidée sans autre choix

### Implementation for User Story 2

- [X] T021 [US2] Dans `AppModel` : `removeSelectedPhoto(fromCollection:)`, `removeSelectedPhotoFromActiveCollection()` ; calcul de la voisine **avant** l'écriture, application après succès (`research.md`, section 6) ; capture de l'identifiant au moment de l'appel ; erreurs par `keywordError`
- [X] T022 [US2] Interface : croix « Retirer » du bloc (`CollectionMembershipPanel.swift`), bouton « Retirer de la collection » de la barre (`KeywordFilterBar.swift`, actif avec une photo sélectionnée), libellés d'accessibilité ; aucune touche associée
- [X] T023 [US2] Point d'arrêt : ciblés `ManualCollectionModelTests`, `ManualCollectionGridTests`, `DecisionSelectionTests`, `DecisionGridTests`, `ManualCollectionLayoutTests`

**Checkpoint**: on range, on retire, la sélection suit, les décisions ne bougent pas.

---

## Phase 5: User Story 3 - Renommer et supprimer sans toucher aux photos (Priority: P3)

**Goal**: gérer ses collections sans perte.

**Independent Test**: collections avec photos et décisions ; renommer puis supprimer l'une : photos et décisions identiques à l'octet près, l'autre collection garde ses photos.

### Tests for User Story 3

- [X] T024 [P] [US3] Étendre `ManualCollectionModelTests` (échouent d'abord) : renommer (nom seul, mêmes photos, survit au relancement) ; refus (vide, déjà pris par une manuelle **ou** une intelligente) avec message, ancien nom conservé, casse de son propre nom permise ; suppression **avec confirmation** (texte « Seul le regroupement est supprimé… ») : annuler ne change rien ; confirmée : membres de **cette** collection disparus, ceux des autres intacts, `cull_decision`, `src_asset`, mots-clés et dossier identiques ; collection affichée supprimée : toute la bibliothèque revient, sélection conservée si visible ; collection **non** affichée supprimée : vue active inchangée ; recréer un même nom : collection vide ; échec du catalogue : collection conservée, message non modal

### Implementation for User Story 3

- [X] T025 [US3] Dans `AppModel` et `Sources/MediaHubCulling/LibraryWindow.swift` : `contextMenu` « Renommer… » / « Supprimer… » et actions d'accessibilité sur la ligne manuelle ; la confirmation de suppression existante adaptée au type (message pour une manuelle) ; suppression de la collection active : `leaveActiveScope()`. `renameCollection` et `deleteCollection` ne sont **pas** modifiées
- [X] T026 [US3] Point d'arrêt : ciblés `ManualCollectionModelTests`, `CollectionModelTests`, `ManualCollectionCatalogTests`, `ManualCollectionLayoutTests`

**Checkpoint**: gérer ses collections est complet, sans perte.

---

## Phase 6: User Story 4 - Photo disparue, dossier inaccessible, fichier remplacé (Priority: P4)

**Goal**: rien de réattribué, rien de caché ; les limites d'identité sont déclarées.

**Independent Test**: collection de photos des fixtures ; supprimer un fichier, en renommer un, en réécrire un en place ; actualiser : la réécrite reste membre, la supprimée et la renommée sont introuvables, le fichier renommé n'est dans aucune collection ; recréer un fichier au chemin d'une photo supprimée ne le rend membre de rien.

### Tests for User Story 4

- [X] T027 [P] [US4] Ajouter dans `Tests/Support/KeywordFixtures.swift` `vanishForMembership(_:)` (trois changements d'un « autre outil » **sur les fixtures temporaires** : une photo supprimée, une renommée, une réécrite en place ; liste des fichiers attendus comme `mutateForRefresh`) et un test sauté sans `CULLING_VANISH_FIXTURES` dans `Tests/CullingMediaTests/KeywordFixtureExportTests.swift` : applique **une fois** à un export intact, refuse tout autre dossier (fichiers attendus absents, `.mediahub`, déjà modifié) ; tests de ces fonctions
- [X] T028 [P] [US4] Étendre `ManualCollectionModelTests` et `ManualCollectionGridTests` (échouent d'abord, avec `vanishForMembership` et la vraie découverte) : après actualisation, la photo réécrite reste membre, la supprimée et la renommée sont introuvables (nombre diminué, **marqueur sur la ligne**, **message avec l'ancien chemin** et « aucun rapprochement »), le fichier renommé n'est dans aucune collection ; fichier recréé au chemin d'une photo supprimée : **nouvel identifiant, dans aucune collection** ; dossier introuvable ou inaccessible : membres comptés, photos indisponibles, **aucun introuvable**, toutes les commandes possibles ; découverte interrompue : aucun introuvable ; sélection vidée si la photo sélectionnée disparaît ; **« Oublier »** : confirmation ; annuler ne change rien ; confirmé : seuls les introuvables de la collection ; relancement : introuvables toujours signalés, 0 fichier relu ; décisions identiques à l'octet près

### Implementation for User Story 4

- [X] T029 [US4] Dans `AppModel` et l'interface : nombre d'introuvables et chemins lus avec la collection (une observation) ; marqueur de la ligne et libellé d'accessibilité (`ManualCollectionSection.swift`) ; message sous la barre de la collection affichée avec « Oublier » (`KeywordFilterBar.swift`, sans `fixedSize` vertical) ; `requestForgetMissingMembers()`, `confirmForgetMissingMembers()`, `cancelForgetMissingMembers()` et la confirmation dans `LibraryWindow.swift` ; la garde du clavier de la feuille s'applique à cette confirmation
- [X] T030 [US4] Mettre à jour `Scripts/demo-library.sh` : option `--vanish [dossier]` (mêmes vérifications que `--refresh`, test de T027 par `CULLING_VANISH_FIXTURES`, un seul appel par dossier) ; documenter dans l'en-tête que `--vanish` supprime et renomme **uniquement** trois fixtures nommées du dossier de démonstration ; l'essayer **une fois** sur un dossier jetable créé sous `/tmp`, puis le supprimer
- [X] T031 [P] [US4] Étendre `ManualCollectionLayoutTests` : message d'introuvables (un chemin, plusieurs, chemin très long), marqueur de ligne, confirmation « Oublier » ouverte : taille minimale 640, trois colonnes, grille qui défile
- [X] T032 [US4] Point d'arrêt : ciblés `ManualCollectionModelTests`, `ManualCollectionGridTests`, `ManualCollectionLayoutTests`, `ManualCollectionCatalogTests`, `KeywordFixtureExportTests`, `KeywordRefreshModelTests`

**Checkpoint**: les disparitions sont signalées sans rien réattribuer ; les limites d'identité sont explicites.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Documentation, vérification, validation, clôture honnête

- [X] T033 [P] Mettre à jour `Tests/README.md` : nouveaux fichiers de test, ce qu'ils vérifient, ce qu'ils ne couvrent pas (rendu de la section, du bloc et du `Menu`, vrai clic droit, VoiceOver, focus après un vrai choix de menu, performances, outil réel qui déplace des fichiers pendant une actualisation, identité durable)
- [X] T034 Lancer `swift test` en entier et `swift build`, comparer avec la base de T001 (397 tests toujours verts, nouveaux tests verts), vérifier qu'aucun test n'ouvre une bibliothèque réelle ni n'écrit hors d'un dossier temporaire ; **contrôle par mutation** : désactiver tour à tour la clé primaire (doublons), la garde de bibliothèque, la requête commune du nombre, la cascade de suppression et la règle « nouvel identifiant jamais rattaché » (par exemple en rattachant par `rel_path`), constater l'échec des tests concernés, restaurer
- [X] T035 Reconstruire la copie de développement isolée (`CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`) sans l'installer ni la lancer dans `/Applications`
- [X] T036 Créer `specs/005-manual-collections/verification.md` : fonctionnalités implémentées ; contrôles automatisés exécutés ; essais manuels de l'utilisateur ; essais restant à faire ; critères de réussite avec preuve et limite ; **limites d'identité déclarées (I4, I5, I7, I8)** et écarts avec l'étude (`research.md`, section 10) ; limites ouvertes (rendu, VoiceOver, performances)
- [X] T037 Faire exécuter `quickstart.md` par l'utilisateur (dossier préparé par `Scripts/demo-library.sh` ; option `--vanish` pour la story 4), puis consigner ses résultats dans `verification.md` **comme siens**, séparément des tests. L'agent n'émet aucune touche système et ne présente pas cet essai comme fait tant que l'utilisateur ne l'a pas rapporté
- [X] T038 Mettre à jour `specs/README.md`, `README.md`, `docs/README.md`, `Status` de `spec.md` et `quickstart.md`, relire `spec.md`, `plan.md`, `contracts/` contre le code livré (corriger les documents ou signaler le code ; aucun texte ne présente un test comme une validation manuelle), puis créer le **commit local dédié** à la slice **après** T037 ou l'acceptation explicite de l'utilisateur ; inspecter le diff ; exclure builds, caches, catalogues et données personnelles ; **aucun push**

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: démarrage immédiat ; T002 avant T015 ; T004 avant T013
- **Foundational (Phase 2)**: dépend de Setup (T003 avant T007), bloque toutes les stories
- **User Stories (Phase 3 à 6)**: dépendent de Foundational. Ordre P1 → P2 → P3 → P4
- **Polish**: dépend des stories retenues ; T038 après T037

### User Story Dependencies

- **US1**: après Foundational. Livre la création, l'ajout, l'affichage et la persistance
- **US2**: s'appuie sur US1 (collection affichée, bloc de la photo)
- **US3**: s'appuie sur US1 (feuille de nom, ligne de la barre latérale)
- **US4**: s'appuie sur US1 ; les tests d'identité du catalogue (T005) précèdent tout code ; le signalement s'ajoute à la ligne et à la barre
- Les stories se retirent dans l'ordre inverse sans casser les précédentes

### Within Each User Story

- Les tests échouent avant l'implémentation
- Le catalogue précède le modèle, le modèle précède l'interface
- T005 avant T006 à T008 ; T010 à T012 avant T013 à T019

### Parallel Opportunities

- T002, T003 et T004 en parallèle de T001
- T005 écrit avant le code ; T010, T011 et T012 en parallèle ; T014 et T015 en parallèle
- T027 en parallèle de T028 ; T033 en parallèle des autres tâches de clôture

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 et Phase 2
2. Phase 3
3. Arrêter et essayer les gestes 1 à 4 de `quickstart.md`
4. Ne pas poursuivre si la disposition de la fenêtre change, si la collection ne montre pas exactement ses membres, si un doublon est possible, ou si une décision est touchée

### Incremental Delivery

1. US1 : créer, ranger, retrouver
2. US2 : retirer, plusieurs collections
3. US3 : renommer, supprimer
4. US4 : disparitions, oubli, script `--vanish`
5. Polish : vérification, essai court de l'utilisateur, commit

---

## Notes

- [P] = fichiers distincts, sans attente mutuelle
- Ne pas ouvrir de bibliothèque, d'image, de sidecar ou de catalogue réels ; ne pas lancer d'application installée ; ne pas installer dans `/Applications`
- Ne jamais émettre de touches système synthétiques ; les tests de clavier livrent leurs événements à un premier répondeur de fenêtre hors écran
- Ne rien écrire dans un dossier de photos : ni mot-clé, ni sidecar, ni fichier annexe (le script `--vanish` n'agit que sur le dossier de démonstration sous `/tmp` ou `$TMPDIR`)
- Ne pas modifier `upsertPhotos`, `removePhotos`, `cull_decision`, les tables `src_`, `renameCollection`, `deleteCollection` ni la liste de formats
- **Ne jamais rattacher une appartenance par chemin** ; ne jamais en écrire depuis une découverte, une lecture ou une actualisation ; ne pas présenter un déplacement ou un renommage comme résolu
- Aucun `.fixedSize(horizontal: false, vertical: true)` sur un texte de largeur flexible (régression de la slice 003)
- **Ce qui reste hors périmètre** (sélection multiple, glisser-déposer, ordre manuel, identité durable, portée multi-bibliothèques) n'est pas traité ici ; les limites des slices 001 à 004 (performances, identité durable, rendu, VoiceOver) non plus

## Notes d'exécution (2026-12-01)

- **T001** : base 397 tests, 0 échec, 2 sautés (commit `415eb5c`) ; arrivée : 486 tests, 0 échec, 3 sautés.
- **T002** : essai hors écran fait (hiérarchie du `Menu`, taille minimale inchangée) ; l'ouverture réelle du menu et le focus après un vrai choix ont été essayés **par l'utilisateur** le 2026-12-01 (réussis). Alternative (feuille de choix) non retenue. Résultat dans `research.md`, section 4.
- **T003, T004** : consignés dans `research.md`, sections 3 et 5. T004 : le comportement d'origine n'est plus exécutable après le refactor ; il est caractérisé par mutation (rétablir l'ancienne garde fait échouer 8 tests).
- **T012** : « menu d'ajout ouvert » **non couvert** par un test (le menu ne s'ouvre pas sans clic système) ; la disposition du bloc, 41 collections et la photo dans 41 collections le sont.
- **T027, T028, T030** : `vanishForMembership` exige un marqueur `.culling-demo-fixtures` posé à la création par le script (ajout par rapport au plan) ; `VanishFixturesTests` (9 tests) et un test de modèle avec la vraie découverte (`testDeletedRenamedAndRewrittenPhotosFollowTheIdentityRulesThroughTheRealDiscovery`). Essai du script fait **une fois** sur des dossiers jetables sous `/tmp`, supprimés ensuite (un défaut de la garde de dossier temporaire, `/tmp` → `/private/tmp`, a été trouvé et corrigé à cette occasion, avec son test de régression).
- **T034** : contrôle par mutation fait (13 mutations, 12 détectées ; la treizième, un `fixedSize` vertical sur un nom du bloc de droite, n'est pas détectée car le bloc défile : elle ne change ni la taille minimale ni les colonnes). Détail dans `verification.md`.
- **T035** : copie isolée reconstruite (`.build/app-test/`), ni installée ni lancée.
- **T037** : fait par l'utilisateur le 2026-12-01 (sept contrôles réussis ; geste 9 non essayé). **T038** : commit local dédié créé après cette validation ; aucun push.
