# Feature Specification: Date de prise de vue en base

**Feature Branch**: `080-date-prise-de-vue` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-16

**Status**: Spec validée par l'auteur le 2026-12-16 (réponses Q-A, Q-B, Q-C intégrées). Implémentée le 2026-12-16 ; passe complète verte (2 471 réussis, 0 échec) ; mesure SC-005 faite ; **validée à la main par l'auteur le 2026-12-16** sur son vrai catalogue ([verification.md](verification.md)).

**Input**: demande de l'auteur du 2026-12-16 : filtrer les photos par date ou par intervalle de dates. Analyse validée le même jour, découpée en deux slices. Cette slice (1/2) met la date en base. La slice 2 ajoutera le filtre « Date » dans « Autres filtres », le nombre de photos sans date et la règle v3 des collections intelligentes.

## Principe

Aujourd'hui, la date de prise de vue n'est stockée nulle part. `CaptureMetadata` la lit, mais seulement pour départager un couple DNG + JPEG, et ne garde rien (« Pas une table »). `Photo` ne connaît que `modifiedAt`, la date du fichier.

Cette slice range, pour chaque photo, **le jour civil de prise de vue lu dans l'EXIF**, ou le fait qu'il n'y en a pas. C'est une donnée `src_` (lue dans le fichier, recalculable). Elle est lue **pendant la passe de lecture des métadonnées qui existe déjà** (mots-clés, personnes, note) : même ouverture du fichier, même transaction, même progression, même annulation.

Le remplissage des photos déjà au catalogue (environ 81 000 dans Librairie) suit le précédent de la slice 006 (personnes) : **une photo qui n'a pas encore de ligne de date est « à relire », une fois**. La passe qui suit l'ouverture de la bibliothèque s'en charge seule, en arrière-plan.

Aucune interface nouvelle dans cette slice. Rien n'est filtré.

Ce qui ne change pas :

- `CaptureMetadata`, `CaptureFacts`, `CaptureInstantParser` et l'appariement des couples (`CatalogCapturePair`, `CapturePairRefresh`) ;
- `FilterCriteria`, `CollectionRule`, le panneau Filtres ;
- `Photo` et la découverte des fichiers ;
- aucune écriture dans un fichier image (principe III).

## Règle de la date

- **Source** : `DateTimeOriginal` du dictionnaire EXIF rendu par ImageIO. À défaut, ou s'il est inutilisable, `DateTimeDigitized`. Rien d'autre.
- **Exclus volontairement** :
  - la date du fichier (`modifiedAt`) : l'application et digiKam écrivent dans les originaux et la changent ;
  - `TIFF DateTime` : c'est la date de la dernière modification par un logiciel, pas celle de la prise de vue ;
  - le dossier `AAAA/MM` : ce repli sera rediscuté après la mesure de fin de slice (décision Q1).
- **Jour civil** : les dix premiers caractères `AAAA:MM:JJ`, **tels qu'écrits**. Aucune conversion de fuseau, ni `Calendar` ni fuseau de l'ordinateur (même règle que `CaptureInstantParser`). Une photo prise à 23 h à Tokyo reste de ce jour-là.
- **Validité : celle de `CaptureInstantParser`**, sans seconde règle (constat CT-1 du 2026-12-16 : ce parseur vérifie déjà le calendrier, années bissextiles comprises, et l'heure). Une valeur qu'il refuse est « sans date » : chaîne de moins de 19 caractères, séparateurs autres que `:`, zéros de remplissage (`0000:00:00`), jour hors du mois (`2023:02:30`), **heure invalide même si le jour est valide** (`2024:03:17 25:00:00`).
- **Borne d'année ajoutée** : 1800–2200. Le parseur actuel n'en a pas (`0001:01:01` est un instant) ; la borne ne s'applique qu'au jour, l'appariement des couples n'est pas touché.
- **Décalage écrit dans la valeur** (`+09:00`) : le jour est celui écrit, **avant** décalage.
- **Valeur vraisemblable mais suspecte** (`1970:01:01`, appareil sans horloge réglée) : conservée telle quelle. C'est ce que dit le fichier.
- **Heure** : ignorée. Le jour suffit (décision Q2).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une photo lue a son jour de prise de vue en base (Priority: P1)

**Independent Test**: un test de `KeywordIndexer` sur un dossier temporaire avec des JPEG synthétiques dont l'EXIF est fixé (`CullingTestSupport`), suivi d'une lecture du catalogue.

**Acceptance Scenarios**:

1. **Given** un JPEG dont `DateTimeOriginal` vaut `2024:03:17 23:41:05`, **When** la passe de lecture le lit, **Then** sa ligne de date vaut `2024-03-17`, statut `dated`.
2. **Given** un JPEG sans `DateTimeOriginal` mais avec `DateTimeDigitized` `2019:08:02 10:00:00`, **Then** `2019-08-02`, statut `dated`.
3. **Given** les deux champs présents et différents, **Then** `DateTimeOriginal` gagne.
4. **Given** un JPEG sans EXIF, ou avec seulement `TIFF DateTime`, **Then** statut `undated`, sans jour.
5. **Given** une valeur invalide (liste de la règle), **Then** statut `undated`.
6. **Given** une image que la passe ne peut pas lire (`image_status = unreadable`), **Then** statut `unreadable`, sans jour.
7. **Given** un DNG et un JPEG d'un même couple, **Then** chacun a sa propre ligne, lue dans son propre fichier. Le couple n'est pas fusionné.

### User Story 2 - Remplissage automatique des photos déjà au catalogue (Priority: P1)

L'auteur installe la nouvelle version et ouvre Librairie. Après la découverte, la ligne d'état affiche la progression de lecture habituelle (« Lecture … n / total »), sur toutes les photos qui n'ont pas encore de date. Il continue à trier pendant ce temps.

**Independent Test**: un catalogue où des photos ont déjà une lecture `src_meta` à jour mais aucune ligne de date ; `photosNeedingKeywordRead` puis une passe complète.

**Acceptance Scenarios**:

1. **Given** une photo déjà lue (`src_meta` à jour, taille et date du fichier inchangées) sans ligne de date, **Then** `photosNeedingKeywordRead` la rend.
2. **Given** la passe est allée au bout, **Then** chaque photo de la bibliothèque a une ligne de date, quel que soit son statut, et une nouvelle ouverture ne relit plus rien.
3. **Given** une photo `undated` ou `unreadable`, **Then** elle n'est pas relue à chaque ouverture. Seuls la règle actuelle (fichier changé) et le geste explicite « Réessayer » (`retryUnreadable`) la relisent.
4. **Given** la relecture d'une photo inchangée, **Then** ses mots-clés, personnes et note lus (`src_keyword`, `src_tag`, `src_person`, `src_person_read`, `src_file_rating`) sont identiques avant et après. Aucune donnée `cull_` n'est touchée.
5. La progression utilise l'état existant `keywordIndexing` et la ligne d'état existante. Aucun texte nouveau.

### User Story 3 - Annulation et reprise (Priority: P1)

**Acceptance Scenarios**:

1. **Given** la passe est en cours, **When** l'auteur change de bibliothèque, lance « Actualiser » ou quitte l'application, **Then** la passe s'arrête (mécanisme existant : `WorkScope`, `Task.isCancelled`). Aucune transaction ne commence après l'annulation constatée.
2. **Given** une passe arrêtée à 30 000 photos sur 81 000, **When** la bibliothèque est rouverte, **Then** seules les photos sans ligne de date (ou changées) sont relues. Les 30 000 déjà rangées ne le sont pas.
3. **Given** une passe arrêtée, **Then** aucune photo n'a une ligne de date sans la lecture `src_meta` qui va avec : la date est rangée dans la même transaction que les mots-clés.

### User Story 4 - Fichier changé (Priority: P2)

**Acceptance Scenarios**:

1. **Given** une photo datée dont le fichier change (taille ou date de modification), **When** la passe suivante la relit, **Then** sa ligne de date est remplacée par la nouvelle lecture, même si le nouveau résultat est `undated`.
2. **Given** l'application écrit une note ou un mot-clé dans le fichier (écritures autorisées), **Then** la date de prise de vue relue reste la même (ces écritures ne touchent pas l'EXIF de date). Vérifié sur un JPEG par un test.

### Edge Cases

- **GIF et WebP** : la passe actuelle ne les ouvre pas pour les mots-clés (XMP intégré non lu, décision conservée, inchangée). La date, elle, se lit dans l'EXIF et non dans le XMP : elle est lue pour ces formats aussi, par une ouverture ImageIO limitée aux propriétés (décision Q-A). Constat CT-1 : ImageIO garde la date EXIF d'un GIF qu'il écrit ; un GIF d'appareil ou de logiciel peut donc être daté. WebP n'a pas d'encodeur ImageIO : aucun test synthétique, la mesure SC-005 dira ce que contiennent les vrais fichiers.
- **HEIC, PNG, TIFF, DNG** : même lecture ImageIO (`kCGImagePropertyExifDictionary`). Un PNG qui ne porte la date que dans un XMP (sans bloc `eXIf`) est `undated`. La mesure de fin de slice dira si c'est fréquent.
- **Retrait d'une bibliothèque, reconstruction de l'index** : la table de date est effacée avec les autres tables `src_` (`clearKeywordIndex`) et par la cascade sur `src_asset`.
- **Photo relocalisée** (slice 008) : l'identifiant ne change pas, la ligne suit. Si le fichier a changé, la règle de l'US4 s'applique.
- **Volume** : une ligne courte par photo (environ 81 000 lignes pour Librairie). Pas d'index secondaire : la slice 2 filtrera en mémoire.

## Requirements *(mandatory)*

### Fonctionnel

- **FR-001** : nouvelle table `src_capture`, migration `v24-src-capture` :
  - `asset_id INTEGER PRIMARY KEY REFERENCES src_asset(id) ON DELETE CASCADE` ;
  - `status TEXT NOT NULL CHECK (status IN ('dated', 'undated', 'unreadable'))` ;
  - `capture_day TEXT` : `AAAA-MM-JJ`, non `NULL` si et seulement si `status = 'dated'` (contrainte `CHECK`) ;
  - `source TEXT` : `'original'` ou `'digitized'` quand `dated`, `NULL` sinon. Sert au diagnostic et à la mesure, pas au filtre.

  Aucune ligne existante n'est créée par la migration : l'absence de ligne signifie « pas encore lue ».
- **FR-002** : `photosNeedingKeywordRead` rend aussi les photos sans ligne `src_capture` (même forme que la règle « personnes jamais lues » de la slice 006).
- **FR-003** : `PhotoKeywordRead` porte la date lue. `writeKeywordReads` range la ligne `src_capture` **dans la même transaction** que `src_meta`, et une ligne est écrite pour **chaque** photo lue, quel que soit le statut. Sans cela, une photo sans date serait relue à chaque ouverture.
- **FR-004** : la date est lue **pendant la même ouverture** du fichier que les mots-clés (`CGImageSourceCopyPropertiesAtIndex` sur la source déjà ouverte par `MetadataReader`). Pas de seconde ouverture, sauf pour GIF et WebP (Edge Cases).
- **FR-005** : `clearKeywordIndex` efface aussi `src_capture`.
- **FR-006** : lecture pour la slice 2 et pour la mesure : `Catalog.captureDays(inLibrary:) -> [Int64: CaptureDay]` (photos datées seulement) et `Catalog.captureSummary(inLibrary:) -> CaptureSummary` (nombres `dated`, `undated`, `unreadable`, et photos sans ligne). Aucun appel depuis l'interface dans cette slice.
- **FR-007a** : **la relecture de remplissage n'est pas un chemin à part** (décision Q-C). Une photo rendue parce qu'elle n'a pas de ligne `src_capture` est lue par `KeywordIndexer.readPhoto` et rangée par `storeKeywordRead`, exactement comme une photo dont le fichier a changé : mêmes mots-clés, mêmes personnes, même garde `stale` sur `read_at`, et même règle de la slice 072 pour la note (`storeFileRating` : le dernier changement gagne ; une note locale en attente reste si la note du fichier n'a pas changé). Aucun drapeau « remplissage », aucun paramètre qui distingue cette relecture, aucune branche dans `storeKeywordRead`. La seule différence est la raison pour laquelle `photosNeedingKeywordRead` rend la photo.
- **FR-007** : rien de cette slice n'écrit dans un fichier image, ni dans `cull_*`, `dk_*` ou `ai_*`.

### Architecture

- **FR-010** : `CullingCore` : `CaptureDay` (année, mois, jour ; `Comparable` ; constructeur validant ; forme texte `AAAA-MM-JJ`) et `CaptureDayParser.day(fromEXIF:)`, types purs, dans un nouveau fichier `CaptureDay.swift`. Le parseur ne dépend ni de `Calendar` ni du fuseau.
- **FR-011** : `CullingCore` : migration et accès à `src_capture` dans un nouveau fichier `CatalogCapture.swift`. `CatalogKeywords.swift` (476 lignes) ne reçoit que l'appel d'écriture dans la transaction et la condition de relecture.
- **FR-012** : `CullingMedia` : `MetadataReader` rend la date lue avec le résultat (`ImageKeywordResult` ou un champ voisin) ; les doubles de test qui ne lisent pas la date rendent `nil`, et la photo reste « à relire » pour la date, comme pour les personnes.
- **FR-013** : `MediaHubCulling` : aucun changement attendu. Si un ajustement s'avère nécessaire dans `AppModel`, il est signalé et justifié dans `verification.md`.

## Tests

### Caractérisation d'abord (sur le code actuel, avant toute modification de `Sources/`)

Ces tests décrivent le comportement existant sur lequel la slice s'appuie. Ils doivent passer **avant** l'implémentation, et rester verts après.

CT-2, CT-3 et CT-5 existaient déjà : ils sont rattachés, pas dupliqués. Correspondance dans [verification.md](verification.md).

- **CT-1 Lecture EXIF par ImageIO** : sur des JPEG synthétiques, `CaptureMetadata.facts(at:)` rend l'instant de `DateTimeOriginal`, puis celui de `DateTimeDigitized` en son absence, et `nil` sans EXIF ou avec seulement `TIFF DateTime`. Fixe ce que nos fixtures produisent vraiment, avant d'écrire le parseur du jour. `Tests/CullingMediaTests/CaptureMetadataTests.swift` écrit déjà un EXIF par `CGImageDestination` : CT-1 complète ces tests, il n'en crée pas un second montage.
- **CT-2 Relecture d'une photo inchangée** : une photo déjà lue, fichier inchangé, n'est pas rendue par `photosNeedingKeywordRead`. Une photo dont le fichier a changé l'est. Une photo `unreadable` ne l'est qu'avec `retryUnreadable`.
- **CT-3 Règle « une fois » de la slice 006** : une photo lue sans ligne `src_person_read` est rendue une fois, puis plus après la passe.
- **CT-4 Relecture sans effet de bord** : relire une photo inchangée (rendue par la règle « une fois » des personnes, le seul déclencheur de relecture d'un fichier inchangé qui existe aujourd'hui) laisse `src_keyword`, `src_tag`, `src_person`, `src_person_read`, `src_file_rating` et toutes les tables `cull_` identiques (comparaison ligne à ligne). Variante avec une **note locale en attente** différente de la note du fichier : elle reste en attente (règle 072, US1.3). *Constat du 2026-12-16* : seules changent les colonnes d'instant de lecture, `read_at` des tables `src_` et `cull_rating_sync.updated_at` (réécrite à chaque lecture d'une note, même identique ; aucun code ne la relit pour décider). Le remplissage de 81 000 photos réécrira donc cette colonne pour chacune : comportement existant, sans effet visible.
- **CT-5 Annulation** : une passe annulée en cours de lecture n'écrit plus aucun lot après l'annulation, et les photos non rangées restent rendues par `photosNeedingKeywordRead`.
- **CT-6 Écritures autorisées et date** : après une écriture de note (chemin complet `RatingFileWrite.ecrire`), de mots-clés (`KeywordFileWrite.prepare`) ou d'étiquette de choix (`PickLabelFile.write`, JPEG), `CaptureMetadata.facts(at:)` rend le même instant qu'avant. JPEG, PNG, TIFF et HEIC (HEIC simple, sans carte de gain) ; étiquette de choix en JPEG seulement.

### Tests de la slice

- **T-Parse** : `CaptureDayParser` : accepte et refuse exactement ce que `CaptureInstantParser` accepte et refuse (même table de valeurs), plus la borne 1800–2200 ; jour écrit avant décalage ; `1970:01:01` gardé.
- **T-US1** : les sept scénarios, par format pris en charge pour lequel une fixture synthétique existe (JPEG, PNG, TIFF, HEIC).
- **T-US2** : remplissage d'un catalogue v23 migré ; une ligne par photo à la fin ; seconde passe vide ; `undated` et `unreadable` non relues.
- **T-US3** : passe annulée puis reprise : seules les photos sans ligne sont relues.
- **T-US4** : fichier changé, date remplacée, y compris vers `undated`.
- **T-Migration** : v24 sur un catalogue v23 existant, sans perte ; contrainte `CHECK` refuse `dated` sans jour et `undated` avec jour.
- **T-Effacement** : `clearKeywordIndex` et la suppression d'une photo effacent sa ligne.
- **T-Non-régression** : tests existants des mots-clés (003), personnes (006), note lue (019, 072), couples (`CapturePair`) inchangés et verts.

## Success Criteria *(mandatory)*

- **SC-001** : CT-1 à CT-6 écrits et verts sur le code actuel, avant le premier changement de `Sources/`.
- **SC-002** : mutations détectées : écrire la ligne seulement pour `dated` (la seconde passe n'est plus vide, T-US2) ; prendre `DateTimeDigitized` avant `DateTimeOriginal` (T-US1.3) ; ranger la date hors de la transaction de `src_meta` (T-US3) ; convertir au fuseau de l'ordinateur (T-Parse).
- **SC-003** : aucun fichier des couples, de `FilterCriteria` ni de `CollectionRule` ne change.
- **SC-004** : `./Scripts/test.sh full` vert.
- **SC-005** : **mesure sur les bibliothèques réelles**, consignée dans `verification.md` (décision Q1) :
  - pour **Librairie** et **Librairie_Amateur** : nombre de photos `dated`, `undated`, `unreadable`, et sans ligne ;
  - la même répartition **par format** (extension) ;
  - parmi les `undated`, combien sont rangées sous un dossier `AAAA/MM` reconnu (`FolderPeriod`), pour décider du repli ;
  - durée du remplissage initial sur Librairie (une machine, un disque : ordre de grandeur, pas une promesse) ;
  - **avant et après le remplissage**, pour chaque bibliothèque, les avertissements de lecture : « personnes non lues » (`PeopleReadLimits.photosUnread`), « lecture des personnes incomplète » (`PeopleReadLimits.photosPotentiallyIncomplete`) et « mots-clés IPTC potentiellement non lus » (`src_meta.iptc_unread = 1`). Une relecture de fichiers inchangés ne devrait rien changer : tout écart est expliqué dans `verification.md` (par exemple un fichier changé depuis la dernière lecture, ou une correction de lecteur postérieure à la lecture d'origine).
- **SC-006** : validation manuelle par l'auteur, à distinguer des tests : ouverture de Librairie après mise à jour, progression visible, tri possible pendant la passe, changement de bibliothèque en cours de passe puis reprise.

## Hors périmètre

- Le filtre « Date », le contrôle « du … au … », le nombre de photos sans date dans l'interface, la règle v3 : **slice 2**.
- Repli sur le dossier `AAAA/MM` : à rediscuter après la mesure SC-005.
- Affichage de la date de prise de vue dans le panneau d'info de la visionneuse : petite slice ultérieure (Q4, noté dans le suivi des chantiers).
- Heure, fuseau, tri par date de prise de vue.
- Lecture de la date dans le XMP (`exif:DateTimeOriginal`, `photoshop:DateCreated`).
- Un bouton « Arrêter » dédié à la passe de lecture (décision Q-B : l'annulation existante suffit).

## Décisions de l'auteur (2026-12-16)

- **Q1** : les photos sans date EXIF sont exclues du filtre, avec leur nombre affiché. Mesure du nombre sur Librairie et Librairie_Amateur à la fin de cette slice ; si le nombre est important, le repli sur le dossier `AAAA/MM` sera rediscuté.
- **Q2** : le jour suffit.
- **Q3** : remplissage initial automatique, en arrière-plan, avec progression et annulation.
- **Q4** : pas d'affichage dans la visionneuse maintenant ; petite slice ultérieure.
- Découpage : deux slices, la règle v3 dans la slice 2.

- **Q-A** (validée) : la date des GIF et WebP est lue aussi.
- **Q-B** (validée) : l'annulation existante suffit ; pas de bouton « Arrêter ».
- **Q-C** (validée) : le remplissage relit tout le fichier, par le chemin normal, sans cas particulier (FR-007a). La mesure compare les avertissements de lecture avant et après (SC-005).
