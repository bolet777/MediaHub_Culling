---
description: "Task list for the photo keywords slice"
---

# Tasks: Mots-clés des photos et filtre par mot-clé

**Input**: Design documents from `/specs/003-photo-keywords/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/lecture-mots-cles.md, contracts/filtre-mots-cles.md, quickstart.md

**Tests**: Demandés par la spec : consolidation (doublons, casse, accents, hiérarchie), lecture des sources et des sidecars, métadonnées illisibles, lecture incrémentale, conservation des décisions, filtre, avance dans la grille affichée. Les tests XCTest précèdent le code qu'ils couvrent et doivent échouer avant l'implémentation. Ils n'utilisent que des dossiers, fixtures et catalogues temporaires générés et n'émettent aucune touche système. L'essai de la fenêtre reste `quickstart.md`, fait par l'utilisateur.

**Organization**: Tâches groupées par user story. Pas de branche Git, pas d'intégration continue. **Commit** : chaque slice terminée, testée et validée manuellement fait l'objet d'un commit local dédié avant de passer à la suivante (constitution, « Méthode de travail ») ; pour la slice 003, ce commit est créé après l'acceptation de livraison de l'utilisateur (2026-12-01). Aucun push sans demande explicite.

**Statut** (2026-12-01) : **slice close et commitée localement** (aucun push). **Jalon 1** (Phase 1, Phase 2 et User Story 1, **T001 à T022**) : **validé à la main par l'utilisateur**. **Story 2** (**T023 à T033**) : **validée à la main par l'utilisateur** après correction du défaut de disposition de son premier essai (`verification.md`, 3 et 4 bis). **Story 3** (**T034 à T041**) : « Livraison acceptée par l'utilisateur sur la base des tests automatisés ; procédure manuelle d'actualisation non exécutée. » Les tâches de finition sont traitées en T042 à T050 ci-dessous.

**Légende de clôture** : `[x]` = fait et vérifié comme décrit (automatiquement ou par l'utilisateur, selon la note) ; `[ ]` suivi de **NON EXÉCUTÉE** ou **REMPLACÉE** = non faite comme écrite, justifiée dans la note, **jamais présentée comme réussie**. L'acceptation de la livraison (T050) n'est pas un essai manuel.

**Ajustements du 2026-12-01 appliqués aux documents avant le code** : (1) les mots-clés de l'image et du sidecar sont **réunis** avec leur provenance, aucune source ne masque l'autre ; un ancien mot-clé encore présent dans une source reste visible, la synchronisation entre sources n'est pas résolue ; (2) un mot-clé plat n'est fusionné avec un chemin que si un seul chemin de la photo finit par ce nom ; (3) T002 est faite : ImageIO ne réunit pas XMP et IPTC, la règle IPTC est **tranchée le 2026-12-01** : avertissement explicite quand XMP et IPTC existent (`src_meta.iptc_unread`), lecture complète de l'IPTC **différée**, aucun lecteur binaire ; (4) comparaison insensible à la casse et aux variantes Unicode, accents conservés, aucune hiérarchie déduite d'un séparateur dans un champ plat (validée) ; (5) une lecture lente ou en échec ne doit jamais afficher les mots-clés d'une ancienne sélection sur la photo courante. L'identité n'est pas refondue : la limite d'un fichier observé absent pendant une réécriture externe reste documentée.

**Périmètre rappelé** : lire et indexer les mots-clés des images et de leurs sidecars XMP dans le catalogue privé ; les montrer pour la photo sélectionnée ; filtrer la bibliothèque active par un mot-clé ; indiquer et retirer le filtre ; conserver la provenance ; actualiser sans toucher aux décisions. **Hors périmètre** : collections, personnes, catalogue digiKam, Facet, IA, écriture de métadonnées, filtres combinés, règle de priorité réglable.

**Limite d'identité** : l'identité d'une photo reste son chemin. Cette slice ne conserve pas une décision que le code ne garantit pas : un fichier **vu absent** par une découverte puis recréé est une nouvelle photo « Sans décision » (`research.md`, section 3). T034 teste et documente cette limite ; T040 vérifie qu'on ne l'a pas aggravée.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: user story concernée
- Chaque tâche cite un chemin de fichier
- Les champs de `data-model.md` sont cités sous la forme `src_tag.champ`

## Phase 1: Setup

**Purpose**: Base de départ, hypothèses restantes, fixtures

- [x] T001 Lancer `swift test` à la racine du dépôt (`Package.swift`) avant tout changement et noter que les 143 tests des slices 001 et 002 passent (base de comparaison pour T044)
  - *Fait* : base de comparaison de 143 tests (82 + 24 + 37) notée avant tout changement ; elle n'a pas été relancée au début du jalon (aucun changement ne le justifiait).
- [x] T002 [P] Lever les hypothèses de `research.md`, section 1, sur fichiers synthétiques dans un dossier temporaire (programme jetable ou test de caractérisation, aucun fichier réel) : (a) XMP et IPTC **différents** dans une même image (segments assemblés octet par octet) : que renvoie ImageIO, et `iio:hasXMP` suffit-il à classer l'origine ; (b) JPEG tronqué : `ImageDecoder.isReadable` le dit-il illisible ; (c) GIF et WebP avec XMP : lus ou non. Consigner les résultats dans `research.md`, section 1, et corriger `contracts/lecture-mots-cles.md` si le résultat contredit une règle. **Ne pas coder la règle IPTC (T015) avant cette tâche**
  - *Fait* : résultats dans `research.md`, 1 bis. ImageIO ne réunit pas XMP et IPTC ; la règle IPTC est **ouverte**, deux propositions dans le bilan du jalon. Les drapeaux `iio:hasXMP` et `iio:hasIIM` ne se lisent que par leur chemin (`CGImageMetadataCopyStringValueWithPath`), pas dans la liste des balises : un test de `MetadataReaderTests` l'a révélé.
- [x] T003 Créer `Tests/Support/KeywordFixtures.swift` : fabrique des fixtures F01 à F22 de `plan.md` dans un dossier temporaire (XMP selon le format de digiKam, images par ImageIO, sidecars, IPTC seul et fichiers abîmés assemblés à la main), avec les résultats attendus lisibles par les tests ; aucune photo réelle

---

## Phase 2: Foundational

**Purpose**: Les données « mots-clés » dans le catalogue et leur consolidation, communes à toutes les stories

**⚠️ CRITICAL**: Aucune user story ne commence avant cette phase

### Tests

- [x] T004 [P] Écrire `Tests/CullingCoreTests/KeywordNormalizationTests.swift` (échouent d'abord) : sur des valeurs brutes, sans fichier : doublons entre champs et valeurs (F01, F19), casse (F04), formes Unicode composée et décomposée, accents conservés (F05, F05b), séparateurs `/` et `\|`, mot-clé plat contenant `/` (F07), composante vide ou valeur d'espaces ignorée et comptée (F18), absorption par la **dernière** composante seulement, deux branches de même nom (F20), clé stable, orthographe affichée la plus fréquente puis ordre binaire
- [x] T005 [P] Écrire `Tests/CullingCoreTests/KeywordCatalogTests.swift` et mettre à jour `Tests/CullingCoreTests/RelaunchTests.swift` (liste des tables : `src_root`, `src_asset`, `cull_decision`, + `src_meta`, `src_sidecar`, `src_keyword`, `src_tag`) : migration idempotente ; `cull_decision` inchangée par la migration ; retirer une photo supprime ses lignes `src_` et **laisse** sa décision ; photo supprimée jamais réattribuée ; écriture d'une photo en une transaction (une interruption simulée laisse la photo non lue) ; ancêtres dans `src_tag` ; comptes avec descendants ; filtre par chemin ; `Lieux › Architecture` ≠ `Architecture` ≠ `Styles › Architecture` ; effacer puis reconstruire l'index redonne les mêmes lignes ; aucune écriture dans `src_asset` ni `cull_decision`, vérifiée octet par octet

### Implementation

- [x] T006 Créer `Sources/CullingCore/Keyword.swift` : `KeywordPath` (composantes, `path_key`, `display_path`), valeurs brutes (`RawKeyword`), fonctions pures de normalisation et de consolidation du contrat (sections 5 et 6), choix de la source effective (section 7), états de lecture (section 8). Aucun accès fichier ni base
  - *Fait* : pas de type `KeywordPath` ; `KeywordNormalization`, `KeywordConsolidator`, `KeywordSources` et `PhotoKeywordInfo.resolve` (dans `KeywordReading.swift`) portent la normalisation, la réunion et les états.
- [x] T007 Ajouter à `Sources/CullingCore/Catalog.swift` la migration `v3-src-keywords` : `src_meta`, `src_sidecar`, `src_keyword`, `src_tag`, clés étrangères `ON DELETE CASCADE` vers `src_asset`, contraintes `CHECK` de `data-model.md`, index `src_tag(path_key, asset_id)`. Ne pas modifier `v1`, `v2`, `upsertPhotos`, `removePhotos`, `setDecision`
- [x] T008 Ajouter à `Sources/CullingCore/Catalog.swift` l'écriture d'une photo lue (`src_meta`, `src_sidecar`, `src_keyword`, `src_tag` remplacés dans **une transaction**, d'après la fonction pure de T006) et l'effacement de l'index d'une bibliothèque (pour la reconstruction). Aucune écriture dans `src_asset` ni `cull_decision`
- [x] T009 Ajouter à `Sources/CullingCore/Catalog.swift` les lectures et observations : état de lecture et mots-clés d'une photo (source effective, écart avec l'autre source, sidecars) ; liste des mots-clés de la bibliothèque avec comptes, descendants compris, orthographe la plus fréquente ; identifiants des photos d'un mot-clé ; photos à lire (sans `src_meta`, ou taille ou date de l'image différentes, ou sidecar différent) ; observations qui ne publient que les changements (`removeDuplicates`)
- [x] T010 Point d'arrêt : lancer ciblés `KeywordNormalizationTests`, `KeywordCatalogTests`, `RelaunchTests` ; vérifier par `git diff` que `v1`, `v2`, `upsertPhotos`, `removePhotos`, `setDecision` n'ont pas bougé

**Checkpoint**: le catalogue sait ranger, relire et lister des mots-clés, sans fichier ni interface.

---

## Phase 3: User Story 1 - Voir les mots-clés d'une photo (Priority: P1) 🎯 MVP

**Goal**: lire les sources, les ranger, et montrer pour la photo sélectionnée ses mots-clés, leur provenance, et ses états.

**Independent Test**: bibliothèque de fixtures ; sélectionner chaque photo ; le bloc dit ce que la photo porte, d'où cela vient, un seul exemplaire par mot-clé ; une photo illisible n'est jamais « Aucun mot-clé ».

### Tests for User Story 1

- [x] T011 [P] [US1] Écrire `Tests/CullingMediaTests/MetadataReaderTests.swift` (échouent d'abord) : F01 à F22 par le vrai lecteur ; **sidecar tronqué jamais lu à moitié** (F15) ; image illisible jamais « aucun mot-clé » (F16) ; sidecar valide sans mot-clé distinct d'un sidecar illisible (F12) ; IPTC seul et XMP prioritaire (F08, F09, selon T002) ; formats non pris en charge (F21) ; caractérisation de F22 consignée comme telle
  - *Fait* : `MetadataReaderTests` couvre le lecteur seul (champs, IPTC, tronqué, sidecars, lecture seule) ; la matrice F01 à F22 passe par la vraie découverte dans `KeywordIndexingTests`. F09 et F22 sont des **caractérisations**, pas des garanties.
- [x] T012 [P] [US1] Écrire `Tests/CullingMediaTests/SidecarMatchingTests.swift` : `nom.ext.xmp` exact ; `nom.xmp` unique ; ambigu (aucun rattachement, chaque candidate marquée) ; deux sidecars (le plus récent, égalité) ; sidecar sans photo ignoré ; casse et forme Unicode du nom ; fichier caché ignoré ; sidecar d'un autre dossier jamais rattaché (F10, F13, F14)
- [x] T013 [P] [US1] Écrire `Tests/CullingMediaTests/KeywordIndexingTests.swift` (partie lecture) : la seconde phase lit toute la bibliothèque de fixtures et range les résultats attendus ; relancement sans modification : **0 fichier relu** ; une image modifiée : une seule relue ; un sidecar ajouté, modifié, supprimé : la photo seule relue ; un fichier illisible n'arrête pas les autres ; annulation en cours : aucune photo à moitié lue, reprise sur les restantes ; **empreinte du dossier** (nom, taille, date, contenu) identique après lecture, sidecars compris, aucun fichier créé ; `cull_decision` identique après lecture
- [x] T014 [P] [US1] Écrire `Tests/MediaHubCullingTests/KeywordPanelTests.swift` : pour chaque fixture, le modèle expose l'état attendu (avec mots-clés et provenance, sans mot-clé, non lue et sa cause, à venir, écart, sidecar illisible, ambigu, écarté, non pris en charge) ; « Aucun mot-clé » n'est jamais exposé pour une photo non lue ; changer de photo change le bloc ; aucune sélection : pas d'erreur
  - *Fait* : `KeywordPanelTests` vérifie le modèle (la grille n'attend pas la lecture, aucune sélection ancienne affichée, échec, annulation, actualisation) et les textes ; l'état attendu de chaque fixture est vérifié dans `KeywordIndexingTests` (`PhotoKeywordInfo` est ce que le panneau affiche).

### Implementation for User Story 1

- [x] T015 [US1] Créer `Sources/CullingMedia/MetadataReader.swift` : lit les quatre champs XMP intégrés et les mots-clés IPTC en repli (ImageIO), valide un sidecar comme **XML bien formé en entier** avant de l'analyser, rend des valeurs brutes et un état (`read`, `unsupported`, `unreadable`, sidecar `ok`/`unreadable`). Aucune écriture, aucun fichier créé
- [x] T016 [US1] Modifier `Sources/CullingMedia/Discovery.swift` : énumérer aussi les `.xmp` (nom, taille, date), les rattacher selon `contracts/lecture-mots-cles.md`, section 2, sans en faire des photos : `SupportedFormats` et `upsertPhotos` inchangés, aucune ligne `src_asset` pour un sidecar
- [x] T017 [US1] Créer `Sources/CullingMedia/KeywordIndexer.swift` : seconde phase après la découverte, hors acteur principal, lots de 20, une photo par transaction, relecture seulement des photos à lire (T009), progression, annulation (`WorkScope`), erreur d'une photo sans arrêt des autres
- [x] T018 [US1] Brancher la seconde phase dans `Sources/MediaHubCulling/MediaHubCullingApp.swift` : lancée après la découverte d'une bibliothèque `online`, arrêtée au changement de bibliothèque et à la fermeture, progression « Lecture des mots-clés : n sur N » exposée, échec d'écriture dans la bannière non modale de la slice 002 (FR-030)
  - *Fait* : progression dans l'en-tête de la fenêtre, « Lecture des mots-clés… n sur N » ; bannière non modale propre à la lecture (`KeywordErrorBanner`), distincte de `decisionError`.
- [x] T019 [US1] Exposer dans `AppModel` l'état de lecture et les mots-clés de la photo sélectionnée, par observation du catalogue ; jamais de lecture de fichier par l'interface
- [x] T020 [US1] Créer `Sources/MediaHubCulling/KeywordPanel.swift` (bloc « Mots-clés », textes de `contracts/filtre-mots-cles.md`, section 1, provenance en texte, libellés d'accessibilité) et l'intégrer dans `Sources/MediaHubCulling/PhotoPreview.swift` sous « Votre décision » ; progression visible dans `LibraryWindow.swift`
  - *Fait* : `KeywordPanel.swift` ; la liste de la bibliothèque et le filtre sont de la story 2 (non commencée).
- [x] T021 [US1] Vérifier dans `Sources/` : aucun appel de création, écriture, suppression, déplacement ou renommage de fichier dans le code de lecture des mots-clés ; `Package.swift` inchangé
- [x] T022 [US1] Point d'arrêt : lancer ciblés `MetadataReaderTests`, `SidecarMatchingTests`, `KeywordIndexingTests`, `KeywordPanelTests`, puis `DecisionSelectionTests` et `GridKeyboardTests` (la slice 002 ne doit pas bouger) ; vérifier que la grille apparaît avant la fin de la lecture
  - *Fait le 2026-12-01* : 133 tests ciblés passés, puis une passe complète (`swift test`) : 234 tests, 0 échec, 1 sauté par construction (143 de la base + 91 nouveaux) ; **248 tests** après le complément IPTC du même jour (143 + 105), quatre passes complètes consécutives vertes.
  - *Complément du 2026-12-01 (après validation de l'option 2 pour l'IPTC)* : `iptc_unread` dans `src_meta` (migration `v3` complétée : jamais appliquée à un catalogue d'essai ni réel), `KeywordNotice.iptcNotRead`, `KeywordReadLimits` et `keywordReadLimits(inLibrary:)` pour le futur filtre, avertissement dans `KeywordPanel`, « Aucun mot-clé lu » sans mot-clé ; 7 tests de catalogue, 3 d'indexation, 2 de lecteur, 2 de modèle. Hors jalon 1 et **non fait** : l'affichage de la limite dans la barre du filtre (à ajouter à T026 et T029), la lecture directe de l'IPTC (différée).

**Checkpoint**: on lit, on range et on affiche les mots-clés d'une photo. Essayable seul.

---

## Phase 4: User Story 2 - Filtrer la bibliothèque par un mot-clé (Priority: P2)

**Goal**: choisir un mot-clé dans la liste ou dans le bloc, ne montrer que ses photos, indiquer le filtre, le retirer, sans dégrader les décisions ni le clavier.

**Independent Test**: choisir « Lieux › Architecture » ; la grille montre exactement les photos attendues ; « 8 photos sur 29 » ; retirer rend les 29.

### Tests for User Story 2

- [x] T023 [P] [US2] Écrire `Tests/MediaHubCullingTests/KeywordFilterTests.swift` (échouent d'abord, partie modèle) : `displayedPhotos` = photos du chemin et de ses descendants ; sélection vidée si elle sort, jamais remplacée d'elle-même ; sélection conservée au retrait ; filtre retiré au changement de bibliothèque et absent au relancement ; filtre sans photo reste actif avec message ; résultat partiel pendant la lecture ; résultat potentiellement incomplet signalé quand la bibliothèque compte des photos à IPTC non lu, et pas sinon ; un seul filtre à la fois ; nombre « n sur N » de la barre égal au nombre de photos affichées (SC-001) ; texte de recherche de la liste : réduit la liste, casse ignorée, accents conservés, grille inchangée (FR-016)
  - *Fait* : `KeywordFilterTests` (27 tests, modèle réel et vrai indexeur sur les 29 photos de `KeywordFixtures`) : un test par point de la tâche, plus les cas du contrat (parent = descendants, 8 / 6 / 2 photos pour `Lieux › Architecture` / `Architecture` / `Styles › Architecture`). Sans objet pour « absent au relancement » : le filtre n'est pas persisté (aucune écriture dans les préférences), ce que le modèle ne permet pas de tester autrement que par construction. Recherche de la liste : fonction pure `KeywordListSearch` dans `CullingCore`, testée à part (`KeywordListSearchTests`, 4 tests), et observation `observePhotoIDs` (`KeywordCatalogTests`, 1 test).
- [x] T024 [P] [US2] Étendre `KeywordFilterTests` (partie slice 002) : avec filtre actif et avance activée, vingt décisions enchaînées tombent chacune sur la bonne photo **de la grille affichée**, jamais sur une photo masquée, et la sélection reste sur la dernière photo affichée ; sans filtre, comportement de la slice 002 identique ; pastilles inchangées par le filtre ; jeton de focus après chaque choix, retrait ou clic dans le bloc ; décision enregistrée pendant la lecture ni retardée ni modifiée ; **pendant une lecture en cours** (indexeur remplacé par un double suspendu), la grille est déjà affichée, une flèche et un raccourci agissent, et un changement de bibliothèque arrête la lecture (FR-007, SC-007) ; une frappe dans le champ de la liste est du texte, jamais une décision
  - *Fait* : dans `KeywordFilterTests` : vingt décisions enchaînées (avance activée) sur la grille affichée, avance qui saute les photos masquées, fin de grille filtrée, pastilles et décisions inchangées par le filtre, jeton de focus (ouverture, fermeture, choix, retrait), lecture en cours avec indexeur suspendu (grille déjà là, décision enregistrée sans attente et intacte à la fin de la lecture). « Un changement de bibliothèque arrête la lecture » reste couvert par `KeywordPanelTests` (jalon 1). La frappe dans le champ est testée dans `KeywordGridTests` (T025) avec un champ de substitution : le vrai `TextField` SwiftUI ne se pilote pas hors écran.
- [x] T025 [P] [US2] Étendre `Tests/MediaHubCullingTests/GridScrollTests.swift` ou ajouter `KeywordGridTests.swift` : fenêtre hors écran, la grille montre la liste filtrée, les flèches parcourent seulement les photos affichées, la sélection reste visible (défilement conservé), sans touche système
  - *Fait* : `KeywordGridTests` (8 tests, fenêtre hors écran, montage de `DecisionGridTests`) : la grille montre exactement `displayedPhotos`, les flèches ne sortent pas de la grille filtrée, une sélection masquée est vidée aussi dans la grille, les touches décident sur la bonne photo, l'avance suit la grille affichée et s'arrête à sa fin, les lettres tapées dans un champ sont du texte tant que la liste est ouverte, le clavier revient à la grille à la fermeture ou au choix, filtre sans résultat. Le défilement conservé est couvert par `GridScrollTests` (inchangé, vert).

### Implementation for User Story 2

- [x] T026 [US2] Ajouter à `AppModel` (`MediaHubCullingApp.swift`) : filtre actif (un chemin), `displayedPhotos`, comptes d'affichage, indicateur de résultat partiel, **indicateur de résultat potentiellement incomplet** (alimenté par `keywordReadLimits(inLibrary:)`, `iptc_unread`), retrait du filtre au changement de bibliothèque, sélection vidée quand elle sort
  - *Fait* dans `MediaHubCullingApp.swift` : `KeywordFilter`, `keywordFilter`, `displayedPhotos` (+ `photos` reste le total N), `displayedPhotoCount`, `libraryPhotoCount`, `isFilterResultPartial`, `keywordReadLimits` (observation de `observeKeywordReadLimits`), liste (`openKeywordList`, `closeKeywordList`, `libraryKeywords`, recherche), `applyKeywordFilter`, `clearKeywordFilter`. Filtre retiré au changement de bibliothèque (pas à la relance de la même : choix documenté dans `contracts/filtre-mots-cles.md`). Nouveau dans le catalogue : `observePhotoIDs`.
- [x] T027 [US2] Faire suivre à l'avance (`selectPhoto(after:)`) la liste **affichée** ; rien d'autre ne change dans `decide`
  - *Fait* : `selectPhoto(after:)` parcourt `displayedPhotos`. `decide` n'a pas changé.
- [x] T028 [US2] Modifier `PhotoGrid.swift` et `LibraryWindow.swift` pour que la grille reçoive `displayedPhotos` ; conserver pastilles, défilement et sélection
  - *Fait* : `PhotoGrid.swift` n'a **pas** eu besoin de changer (il reçoit déjà une liste de photos et la met à jour par différence) ; `LibraryWindow.swift` lui passe `displayedPhotos` et ajoute la barre et le message de filtre sans résultat. Pastilles, défilement et sélection viennent des tests existants, inchangés.
- [x] T029 [US2] Créer `Sources/MediaHubCulling/KeywordFilterBar.swift` : barre « Filtre : … · n photos sur N », mention de résultat partiel, **mention distincte de résultat potentiellement incomplet** (IPTC non lu, `contracts/filtre-mots-cles.md`, section 3), bouton « Retirer le filtre », message de grille vide
  - *Fait* : `KeywordFilterBar` (barre, mention de résultat partiel, mention distincte de résultat potentiellement incomplet, « Retirer le filtre »), `KeywordFilterText` (textes purs testés). Message de grille vide dans `LibraryWindow.swift`.
- [x] T030 [US2] Dans `KeywordFilterBar.swift` : liste des mots-clés de la bibliothèque (indentation, comptes, ordre), champ de saisie qui réduit la liste sans filtrer la grille, ouverture depuis la barre de filtres
  - *Fait* : `KeywordListView` dans `KeywordFilterBar.swift` : indentation par profondeur (le chemin entier pendant une recherche), nombre par ligne, phrase qui dit ce que signifient les nombres, état de lecture, champ de recherche.
- [x] T031 [US2] Brancher le clic sur un mot-clé du bloc (T020) vers le filtre ; rendre le clavier à la grille après tout choix, retrait ou fermeture de la liste ; la saisie dans le champ reste du texte (garde de la slice 002)
  - *Fait* : les lignes du bloc `KeywordPanel` sont des boutons (sans focus clavier). Après tout choix, retrait ou fermeture : `requestGridFocus()`. Choix de contrat précisé : pendant que la liste est ouverte, `requestGridFocus()` ne fait rien (sinon le retour dans la fenêtre volerait le focus au champ).
- [x] T032 [US2] Libellés d'accessibilité de la liste, de la barre et du bouton ; annonce `NSAccessibility` quand le filtre change ; sens jamais porté par la couleur seule
  - *Fait* (rendu et VoiceOver non testables hors écran, essai manuel) : libellés « Mot-clé Lieux › Architecture, 3 photos » (liste) et « Mot-clé : …, provenance … » (bloc), bouton « Retirer le filtre … », bouton « Mots-clés », champ, avertissements ; annonce `NSAccessibility` au changement de filtre ; état actif par `isSelected` et texte, pas par la couleur seule.
- [x] T033 [US2] Point d'arrêt : ciblés `KeywordFilterTests`, `DecisionGridTests`, `DecisionSelectionTests`, `GridKeyboardTests`, `GridScrollTests` ; la slice 002 reste verte
  - *Fait* : `KeywordFilterTests`, `DecisionGridTests`, `DecisionSelectionTests` verts pendant le développement (les deux dernières suites relancées cinq fois de suite pour la question de l'attente SQLite) ; passe complète : **293 tests, 0 échec, 1 sauté** (`MediaHubCullingTests` 133, `CullingMediaTests` 64, `CullingCoreTests` 96, dont 5 tests de régression de disposition `KeywordLayoutTests` ajoutés après l'échec de l'essai manuel : la passe de 288 ne montait jamais la fenêtre entière et n'avait pas vu le défaut) ; une première passe complète (286) avait précédé l'ajout de deux tests de `KeywordFilterTests`, la passe finale les inclut. `GridKeyboardTests` et `GridScrollTests` n'ont pas été relancés seuls : aucun de leurs fichiers ni de `PhotoGrid.swift` n'a changé, ils sont dans la passe complète.
  - *Validation manuelle de l'utilisateur, réalisée par lui le 2026-12-01, séparée des tests ci-dessus* : les sept contrôles manuels de la story 2 passent (recherche, filtrage et compteurs, retrait du filtre, sélection et aperçu, tri sous filtre, clavier, changement de bibliothèque) ; l'ouverture du menu et le défilement sont confirmés après la correction. Aucun autre détail d'essai n'est consigné.

**Checkpoint**: on choisit « Architecture » et on retrouve les photos. Essayable seul, avec ou sans actualisation.

---

## Phase 5: User Story 3 - Actualiser les mots-clés sans toucher aux décisions (Priority: P3)

**Goal**: les mots-clés suivent les fichiers modifiés par un autre outil ; les décisions ne bougent pas ; la grille et la sélection restent.

**Independent Test**: retirer « Architecture » d'une photo, l'ajouter à une autre (image, puis sidecar seul), actualiser : une photo sort, l'autre entre ; les décisions sont identiques ; les photos non modifiées ne sont pas relues.

### Tests for User Story 3

- [x] T034 [P] [US3] Étendre `KeywordIndexingTests` (partie identité) : mot-clé ajouté dans l'image, dans le sidecar seul, sidecar supprimé, image remplacée sur place : même `Photo.id` et **lignes `cull_decision` identiques à l'octet près**, `updated_at` compris (SC-005) ; fichier **vu absent** par une découverte complète puis recréé : **nouvelle** photo sans décision, ancienne décision inerte (limite documentée, test de caractérisation, non présenté comme une fonction) ; fichier renommé ou déplacé avec son sidecar : nouvelle photo ; sidecar déplacé seul : mots-clés effectifs changent, photo inchangée ; image momentanément illisible : photo inchangée, mots-clés « non lus », relus ensuite ; reconstruction de l'index (effacer puis actualiser) : mêmes mots-clés, `cull_` identiques (SC-009)
  - *Fait* (2026-12-01) : dans le **nouveau** fichier `Tests/CullingMediaTests/KeywordRefreshTests.swift` (12 tests, pas dans `KeywordIndexingTests`), sur le vrai indexeur et des fixtures temporaires : mot-clé ajouté et retiré dans l'image, sidecar ajouté, modifié, corrompu, réparé, supprimé, image remplacée sur place : même `Photo.id`, lignes `cull_decision` identiques à l'octet près (SC-005) ; actualisation sans changement : 0 photo relue ; IPTC recalculé ; image momentanément illisible : « non lue » puis relue ; **limite d'identité caractérisée comme telle** (vue absente puis recréée : nouvelle photo, ancienne décision inerte) ; photo renommée avec son sidecar, sidecar déplacé seul ; reconstruction de l'index (SC-009) ; photo disparue entre découverte et lecture : comptée « non relue » ; lecture ancienne qui finit après une lecture récente : n'écrase pas (`SlowReader`) ; dossier jamais écrit. S'y ajoutent 4 tests de `KeywordCatalogTests` pour le refus d'écriture d'une lecture plus ancienne (`.stale`).
- [x] T035 [P] [US3] Étendre `KeywordFilterTests` (actualisation) : « Actualiser » ne vide ni la grille ni la sélection ; sélection et filtre conservés si la photo existe encore et reste visible ; un filtre qui ne trouve plus rien reste actif avec son message ; une seconde demande pendant une actualisation est ignorée ; bibliothèque absente : les mots-clés lus restent filtrables ; **échec d'écriture du catalogue pendant la lecture** (déclencheur SQLite réversible, comme `blockWrites` de la slice 002) : bannière non modale, photos déjà lues conservées, grille et décisions inchangées (FR-030) ; l'empreinte du dossier reste identique après filtre et actualisation (SC-006)
  - *Fait* (2026-12-01) : `Tests/MediaHubCullingTests/KeywordRefreshModelTests.swift` (16 tests, nouveau fichier) : grille jamais vidée, sélection, filtre, résultats et compteurs, décisions et dossier inchangés (8 → 7 pour « Lieux › Architecture ») ; bilan chiffré ; sélection qui sort des résultats : vidée avec l'aperçu, aucune autre photo choisie ; filtre sans résultat resté actif ; provenances et avertissements recalculés ; demandes répétées ignorées (une seule lecture lancée, y compris pendant la lecture d'ouverture) ; sans bibliothèque : rien ; changement de bibliothèque pendant une lecture ; résultat d'une ancienne lecture qui arrive après une plus récente ; échec : données dites anciennes ; **échec d'écriture du catalogue** par déclencheur SQLite réversible : bannière non modale, grille et décisions conservées ; bibliothèque absente : mots-clés filtrables et dits anciens ; clavier et décisions après actualisation ; textes d'avancement. Plus 3 tests de `KeywordGridTests` (vraie grille : photos et sélection conservées, sélection vidée sans autre choix, défilement conservé) et 2 de `KeywordLayoutTests` (ligne d'avancement, avertissement et bilan : taille minimale et trois colonnes inchangées, même à 1020 × 640 avec filtre).

### Implementation for User Story 3

- [x] T036 [US3] Ajouter à `AppModel` une actualisation de la bibliothèque active qui relance la découverte et la lecture **sans** remettre à zéro photos, sélection ni filtre (aujourd'hui `select(libraryID:restart:)` les vide) ; une seule actualisation à la fois ; l'ouverture et le relancement gardent leur comportement
  - *Fait* : `AppModel.refresh()` relance la découverte et la lecture par le chemin de l'ouverture (`refreshAccessAndDiscover(…, kind: .refresh)`) sans passer par `select(libraryID:restart:)` : photos, sélection et filtre ne sont pas remis à zéro. `activeRun` est posé de façon synchrone et ne tombe qu'à la fin de la lecture (`runFinished`) : une demande pendant la découverte **ou** la lecture est ignorée, sans tâche concurrente. Une lecture plus ancienne ne peut pas écraser une plus récente : garde de portée (`WorkScope`) dans le modèle, et refus du catalogue d'une lecture dont `read_at` est antérieur (`KeywordWriteResult.stale`) ; `readAt` est l'instant où la lecture de la photo **commence**. Une découverte annulée ne retire plus de photo (`Discovery.swift`).
- [x] T037 [US3] Ajouter la commande « Actualiser » (⌘R) dans `MediaHubCullingApp.swift`, active seulement quand une bibliothèque est affichée ; vérifier qu'aucune commande existante n'utilise ⌘R
  - *Fait* : `RefreshMenuItem` (« Actualiser », ⌘R, `.disabled(!model.canRefresh)`) dans le groupe de commandes de `MediaHubCullingApp.swift`, après « Ajouter un dossier… » ; la seule autre commande à raccourci est ⌘O (vérifié par recherche de `keyboardShortcut`). Le vrai ⌘R **n'est pas testé** (aucune touche système) : essai manuel, `quickstart.md`, section 5.
- [x] T038 [US3] Message de grille vide du filtre sans résultat (T029) alimenté par l'actualisation ; le filtre ne se retire jamais seul
  - *Fait* : aucun nouveau message ; le message de grille vide et la barre « Filtre : … · 0 photo sur N » de T029 suivent l'actualisation (test : un filtre qui ne trouve plus rien reste actif, le filtre ne se retire jamais seul). Le texte d'avancement (« Actualisation : lecture des mots-clés, n sur N ») et la ligne d'état (`KeywordRefreshStatusLine`) sont nouveaux.
- [x] T039 [US3] Implémenter les cas d'échec testés en T035 : lecteur qui échoue sur un fichier, écriture catalogue en échec : bannière non modale, photos déjà lues conservées, grille et décisions inchangées (FR-030)
  - *Fait* : lecture impossible ou arrêtée : jamais « Aucun mot-clé » ; `keywordFreshness` dit si les données affichées sont **anciennes** (dossier introuvable, parcours en échec, lecture arrêtée, fichiers non relus) et la ligne d'état le montre sans fenêtre modale ; échec d'écriture du catalogue : bannière existante, photos déjà lues, grille et décisions inchangées (FR-030). Les photos dont un fichier est illisible sont comptées dans le bilan (« n photos ont un fichier illisible »).
- [x] T040 [US3] Vérifier par `git diff` que `upsertPhotos`, `removePhotos`, `setDecision`, `SupportedFormats` et les migrations `v1` et `v2` n'ont pas changé, et que l'identité reste celle de la slice 001 ; consigner dans `verification.md` que l'exposition à la disparition momentanée d'un fichier n'a pas été aggravée par le code (et reste une limite)
  - *Fait* (2026-12-01), par `git diff` : `upsertPhotos`, `removePhotos`, `setDecision`, `SupportedFormats` et les migrations `v1` et `v2` n'ont pas changé ; `Catalog.swift` n'a que la migration `v3` (slice 003) et deux visibilités élargies (`pool`, `fetchPhotos`). Seul `Discovery.swift` change côté slice 001, de deux façons : l'énumération des `.xmp` (jalon 1) et un contrôle d'annulation **avant** `removePhotos`, qui ne retire rien quand la découverte est remplacée par une plus récente. Il ne **réduit** pas l'exposition à la disparition momentanée d'un fichier (une découverte complète qui ne voit pas un fichier le retire toujours) et ne l'**aggrave** pas : cette limite reste documentée, testée comme telle (T034) et non corrigée.
- [x] T041 [US3] Point d'arrêt : ciblés `KeywordIndexingTests`, `KeywordFilterTests`, `DecisionDiscoveryTests`, `RelaunchTests`
  - *Fait* (2026-12-01) : ciblés `KeywordRefreshTests`, `KeywordRefreshModelTests`, `KeywordCatalogTests`, `KeywordGridTests`, `KeywordLayoutTests` verts ; `KeywordIndexingTests`, `DecisionDiscoveryTests`, `RelaunchTests` compris dans la passe complète de T044. **Contrôle par mutation** : la garde `.stale` du catalogue, la garde de portée de `keywordIndexingEnded` et le refus des demandes répétées ont été désactivés **ensemble, en une seule passe** : les tests d'écriture plus ancienne de `KeywordCatalogTests`, le test `SlowReader` de `KeywordRefreshTests` et, dans `KeywordRefreshModelTests`, les tests de demandes répétées, de demande pendant l'ouverture et d'ancienne lecture tardive ont échoué (7 échecs de ce fichier) ; code remis en état ensuite (passe complète de T044 faite après). Chaque garde n'a pas été désactivée isolément.

**Checkpoint**: les trois stories fonctionnent ensemble sur des données temporaires.

---

## Phase 6: Polish

**Purpose**: Documentation, vérification et clôture honnête

- [ ] T042 [P] Créer `Scripts/make-keyword-fixtures.swift` : génère les fixtures de `quickstart.md` dans un dossier **temporaire que l'utilisateur désigne** (jamais dans une bibliothèque), à partir du même code que `KeywordFixtures` ; **refuse** un dossier existant non vide, un dossier qui contient `.mediahub` ou qui ressemble à une bibliothèque, et crée seulement son propre dossier ; n'écrit rien ailleurs ; ne lit aucune bibliothèque
  - **REMPLACÉE, non créée comme écrite** (2026-12-01) : la tâche demandait un script `Scripts/make-keyword-fixtures.swift`. Les deux commandes de `KeywordFixtureExportTests` (`CULLING_EXPORT_FIXTURES`, `CULLING_MUTATE_FIXTURES`) font le même travail à partir du même code que les tests (`KeywordFixtures`), refusent un dossier non vide, une bibliothèque (`.mediahub`) ou un dossier déjà modifié, et ont été essayées sur un dossier jetable. Un script séparé dupliquerait ce code ; **aucun script ajouté**, donc aucun contrôle de script à lancer. La procédure manuelle qui les utilise (`quickstart.md`, section 5) **n'a pas été exécutée par l'utilisateur**.
- [x] T043 [P] Mettre à jour `Tests/README.md` : les nouveaux fichiers de test, ce qu'ils vérifient et ce qu'ils ne couvrent pas (rendu, VoiceOver, ⌘R réel, sandbox, fichiers écrits par digiKam, outil externe qui réécrit pendant une actualisation)
  - *Fait* : `Tests/README.md` mis à jour (nouveaux fichiers, comptes, ce qui n'est pas couvert).
- [x] T044 Lancer `swift test` en entier et `swift build`, comparer avec la base de T001 (143 tests toujours verts, nouveaux tests verts), vérifier qu'aucun test n'ouvre une bibliothèque réelle ni n'écrit hors d'un dossier temporaire
  - *Fait* (2026-12-01) : `swift build` et `swift test` en entier : **331 tests, 0 échec, 2 sautés** (`MediaHubCullingTests` 154, `CullingMediaTests` 77, `CullingCoreTests` 100), contre 293 avant la story 3 (+38 : 37 exécutés, 1 sauté) et 143 au départ de la slice. Les deux sautés écrivent seulement si une variable d'environnement le demande. Dossiers, catalogues et préférences de tous les tests sont temporaires. Aucune touche système.
- [x] T045 Reconstruire la copie de développement isolée (`CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`) sans l'installer ni la lancer dans `/Applications`
  - *Fait* (2026-12-01) : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` : copie isolée reconstruite dans `.build/app-test/`, non lancée ; rien dans `/Applications`.
- [x] T046 Créer `specs/003-photo-keywords/verification.md` : fonctionnalités implémentées ; contrôles automatisés exécutés ; essais manuels de l'utilisateur ; essais restant à faire ; critères de réussite avec preuve et limite ; **effet sur l'identité** ; limites ouvertes (fichiers écrits par un vrai digiKam, GIF et WebP, XMP abîmé, rendu et VoiceOver, ⌘R réel, sandbox, performances)
  - *Fait* (2026-12-01) : `verification.md` distingue implémenté, contrôles automatisés, essais manuels de l'utilisateur (jalon 1, story 2), essais non exécutés (story 3, finition), preuves et limites, effet sur l'identité (section 6).
- [ ] T047 Faire exécuter `quickstart.md` par l'utilisateur, avec son clavier et sa souris, puis consigner ses résultats dans `verification.md` comme siens. L'agent n'émet aucune touche système et ne présente pas ces essais comme faits tant que l'utilisateur ne les a pas rapportés. Inclut la lecture d'un sidecar dans un dossier choisi par le panneau système (sandbox)
  - **NON EXÉCUTÉE** (2026-12-01) : l'utilisateur a choisi de ne pas faire l'essai manuel de l'actualisation (`quickstart.md`, section 5) ni le reste des sections de finition (6 à 8). Rien n'est consigné comme réussi. Les essais manuels déjà rapportés (jalon 1, story 2) sont conservés tels quels. Reste non vérifié à la main : le vrai ⌘R, le rendu de la ligne d'avancement, de l'avertissement et du bilan, VoiceOver, la persistance après un vrai relancement et l'empreinte du dossier sur la copie isolée, la lecture d'un sidecar choisi par le panneau système (sandbox), un vrai outil qui réécrit pendant l'actualisation.
- [x] T048 Mettre à jour `specs/README.md`, `README.md`, `docs/README.md` et `Status` de `spec.md` avec le statut de la slice, une fois T044 et T047 faits
  - *Fait* (2026-12-01) : `specs/README.md`, `README.md`, `docs/README.md` et `Status` de `spec.md` portent le statut de clôture, avec l'acceptation de livraison de la story 3 et la réserve explicite.
- [x] T049 Relire `spec.md`, `plan.md`, `contracts/` et `quickstart.md` contre le code livré ; corriger les écarts dans les documents ou signaler le code ; vérifier qu'aucun texte ne présente un test hors écran comme une validation manuelle
  - *Fait* (2026-12-01) : relecture de `spec.md`, `plan.md`, `contracts/` et `quickstart.md` contre le code livré. Écarts corrigés dans les documents : script T042 retiré de `plan.md` et du quickstart (remplacé par les deux commandes d'export et de modification), contrat « Actualiser » (section 6) aligné sur le code (avancement, bilan, données anciennes, ordre des lectures), contrat de lecture (ordre). Aucun écart de comportement entre la spec et le code pour la story 3 (scénarios 1 à 8 couverts par les tests de `KeywordRefreshTests` et `KeywordRefreshModelTests` ; aucun test hors écran n'est présenté comme une validation manuelle)
- [x] T050 Acceptation de livraison (2026-12-01) : « Livraison acceptée par l'utilisateur sur la base des tests automatisés ; procédure manuelle d'actualisation non exécutée. » Les limites connues (`verification.md`, 5 et 6) restent au suivi, **sans être traitées**. Ce n'est ni un essai manuel ni une validation de la story 3.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: démarrage immédiat
- **Foundational (Phase 2)**: dépend de Setup (T003), bloque toutes les stories
- **User Stories (Phase 3 à 5)**: dépendent de Foundational. Ordre prévu P1 → P2 → P3
- **Polish**: dépend des stories retenues

### User Story Dependencies

- **US1**: après Foundational et T002 (règle IPTC). Livre la lecture, le rangement et l'affichage
- **US2**: s'appuie sur les lectures du catalogue (T009), sur l'état de lecture exposé par `AppModel` (T019) et sur le bloc (T020) ; ajoute le filtre et la liste
- **US3**: s'appuie sur la seconde phase (T017, T018) et sur le filtre (T026) ; ajoute l'actualisation et les cas d'identité. La partie « identité » de T034 peut être préparée dès Foundational
- Les stories se retirent dans l'ordre inverse sans casser les précédentes

### Within Each User Story

- Les tests échouent avant l'implémentation
- Le catalogue précède le lecteur, le lecteur précède la seconde phase, la seconde phase précède le modèle, le modèle précède l'interface
- Une story est essayable avant la suivante
- T006 avant T007 à T009 ; T015 avant T017 ; T016 avant T017 ; T026 avant T027 à T031

### Parallel Opportunities

- T002 et T003 en parallèle de T001
- T004 et T005 en parallèle ; T006 ensuite, puis T007, T008, T009
- T011, T012, T013 et T014 en parallèle ; T015 et T016 en parallèle
- T023, T024 et T025 en parallèle
- T034 et T035 en parallèle
- T042 et T043 en parallèle

---

## Parallel Example: Foundational

```text
T004 Tests/CullingCoreTests/KeywordNormalizationTests.swift
T005 Tests/CullingCoreTests/KeywordCatalogTests.swift
T006 Sources/CullingCore/Keyword.swift
```

## Parallel Example: User Story 1

```text
T011 Tests/CullingMediaTests/MetadataReaderTests.swift
T012 Tests/CullingMediaTests/SidecarMatchingTests.swift
T013 Tests/CullingMediaTests/KeywordIndexingTests.swift
T015 Sources/CullingMedia/MetadataReader.swift
T016 Sources/CullingMedia/Discovery.swift
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 et Phase 2
2. Phase 3
3. Arrêter et essayer `quickstart.md`, sections 1 et 2
4. Ne pas poursuivre si une photo illisible s'affiche « Aucun mot-clé », si un sidecar tronqué est lu à moitié, ou si la grille met plus de temps à apparaître qu'avant la slice

### Incremental Delivery

1. US1 : lire et voir
2. US2 : filtrer et retrouver « Architecture »
3. US3 : actualiser sans toucher aux décisions
4. Polish : documentation, vérification, essai de l'utilisateur

### Parallel Team Strategy

Une personne suffit. Après le socle, les tests de chaque story peuvent être préparés pendant que US1 est assemblée.

---

## Notes

- [P] = fichiers distincts, sans attente mutuelle
- Pas de CI ni de mécanisme de distribution dans cette slice. Commit local dédié par slice terminée, testée et validée à la main (slice 003 : créé sur acceptation de livraison explicite de l'utilisateur, la story 3 n'ayant pas été essayée à la main) ; builds, caches, catalogues et données personnelles exclus ; aucun push sans demande explicite
- Ne pas ouvrir de bibliothèque, d'image, de sidecar ou de catalogue réels ; ne pas lancer d'application installée ; ne pas installer dans `/Applications`
- Ne jamais émettre de touches système synthétiques ; les tests de clavier livrent leurs événements à un premier répondeur de fenêtre hors écran
- Ne pas modifier `upsertPhotos`, `removePhotos`, `cull_decision` ni la liste de formats : l'identité reste celle de la slice 001 ; ne rien promettre de plus sur la conservation des décisions
- Ne rien écrire dans un dossier de photos : ni mot-clé, ni sidecar, ni fichier annexe
- Les limites non vérifiées des slices 001 et 002 (performances, volumes externes, vraies photos HEIC et WebP, EXIF et orientation, rendu de la bannière d'erreur, VoiceOver, identité durable) ne sont pas traitées ici
- Les collections, y compris la collection intelligente « Architecture », viendront dans une slice ultérieure
