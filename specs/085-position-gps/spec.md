# Feature Specification: Position GPS en base, ligne de coordonnées et ouverture dans Plans

**Feature Branch**: `085-position-gps` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-17

**Status**: Spec validée par l'auteur le 2026-12-17 (Q-A, Q-B, Q-C tranchées). Caractérisation faite le 2026-12-17 (CT-1 à CT-7 verts sur le code actuel, CT-6 fait avec un appel temporaire retiré ensuite ; [verification.md](verification.md)). Constats de CT-1 reportés ci-dessous (règle, Edge Cases, T-US1). Règle « EXIF, sinon XMP intégré » confirmée par l'auteur le 2026-12-17. **Implémentée le 2026-12-17** ; passe complète verte (2 586 réussis, 86 sautés, 0 échec) ; 6 mutations détectées ; mesure SC-005 faite. **Validée manuellement par l'auteur le 2026-12-17 (SC-006).**

**Input**: demande de l'auteur du 2026-12-17 : afficher la position GPS de la photo dans l'inspecteur, si elle existe. Analyse validée le même jour (réponses Q1 à Q4 ci-dessous). Cette slice range la position en base, l'affiche en texte et ouvre Plans au clic. La carte intégrée (086) sera décidée après quelques jours d'usage.

## Principe

Aujourd'hui, aucune position n'est lue ni stockée : aucune référence à `kCGImagePropertyGPSDictionary` dans `Sources/`.

Cette slice range, pour chaque photo, **la latitude et la longitude lues dans le dictionnaire GPS EXIF rendu par ImageIO**, ou le fait qu'il n'y en a pas. C'est une donnée `src_` (lue dans le fichier, recalculable). Même modèle que la date (080) :

- lue **pendant la passe de lecture des métadonnées qui existe déjà**, dans `CGImageSourceCopyPropertiesAtIndex` déjà appelé pour la date : même ouverture du fichier, même transaction, même progression, même annulation ;
- remplissage des photos déjà au catalogue par la **règle « une fois »** (006, 080) : une photo sans ligne de position est rendue une fois par `photosNeedingKeywordRead`, puis lue par le chemin normal.

L'inspecteur affiche une **ligne de coordonnées** sous la ligne d'info, lue dans le catalogue (même modèle que la 082). Un clic sur cette ligne **ouvre l'app Plans** à cette position. **L'application n'obtient aucun accès réseau** : c'est Plans, app séparée, qui charge sa carte.

Ce qui ne change pas :

- `src_capture`, la date, le filtre de date (080 à 083) ;
- la ligne d'info (« JPEG · 10,8 Mo · 17 mars 2024 ») ;
- les droits du bac à sable (`.entitlements`) : aucun ajout ;
- `FilterCriteria`, `CollectionRule` : pas de filtre par lieu ;
- aucune écriture dans un fichier image (principe III).

## Règle de la position

- **Source** : `kCGImagePropertyGPSDictionary` des propriétés de l'image 0 rendues par ImageIO. Clés : `Latitude`, `LatitudeRef`, `Longitude`, `LongitudeRef`. Rien d'autre.
- **XMP intégré (constat CT-1)** : quand l'EXIF n'a pas de GPS, ImageIO **fabrique** ce dictionnaire à partir de `exif:GPSLatitude` / `exif:GPSLongitude` d'un XMP **intégré** au fichier. Quand les deux existent et diffèrent, l'EXIF gagne, quel que soit l'ordre des segments. La position lue est donc « ce qu'ImageIO rend » : EXIF, sinon XMP intégré. Aucun code de la 085 ne lit le XMP lui-même, et aucun `.xmp` voisin n'est lu (principe IV).
- **Exclus volontairement** : les sidecars (aucun n'est lu), l'altitude (Q4), le cap, la vitesse, l'horodatage GPS, la base digiKam.
- **Signe** : ImageIO rend des valeurs sans signe ; le signe vient de la référence. `S` rend la latitude négative, `W` la longitude négative. Référence comparée sans tenir compte de la casse.
- **Valide** (statut `located`) seulement si **les quatre clés** sont présentes et :
  - latitude et longitude sont des nombres finis ;
  - `LatitudeRef` ∈ {`N`, `S`}, `LongitudeRef` ∈ {`E`, `W`} ;
  - après signe, latitude dans [-90, 90], longitude dans [-180, 180] ;
  - **pas `0,0`** : latitude et longitude toutes deux nulles valent position absente (Q2). Une seule des deux nulle reste valide (équateur, méridien de Greenwich).
- Sinon : statut `unlocated` (sans position). Une référence manquante **ne se devine pas**.
- **Valeur stockée** : le nombre lu, signé, en `REAL`, sans arrondi. L'arrondi n'existe qu'à l'affichage.
- **Pas d'autre contrôle** : `GPSStatus` (`V`, mesure non valide) et `GPSMeasureMode` ne décident rien (Q-B). `GPSStatus` est seulement compté par la mesure SC-005.
- **Précision (constat CT-1)** : l'EXIF code degrés, minutes, secondes en rationnels. Une valeur écrite `48.858374` revient `48.858375` (JPEG, PNG, TIFF, HEIC) ou `48.8583733…` (GIF) : écart sous 1e-5 degré, sous l'arrondi d'affichage. Les tests comparent avec une tolérance de 1e-5.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une photo lue a sa position en base (Priority: P1)

**Independent Test**: un test de `KeywordIndexer` sur un dossier temporaire avec des images synthétiques dont le dictionnaire GPS est fixé, suivi d'une lecture du catalogue.

**Acceptance Scenarios**:

1. **Given** un JPEG avec `48.85837 N, 2.29448 E`, **When** la passe de lecture le lit, **Then** sa ligne vaut `located`, latitude `48.85837`, longitude `2.29448`.
2. **Given** `33.8688 S, 151.2093 E`, **Then** latitude `-33.8688`. **Given** `40.7128 N, 74.0060 W`, **Then** longitude `-74.0060`.
3. **Given** un JPEG sans dictionnaire GPS, **Then** statut `unlocated`, sans coordonnées.
4. **Given** `0, N, 0, E`, **Then** `unlocated` (Q2). **Given** `0, N, 2.29448, E`, **Then** `located`.
5. **Given** une latitude hors bornes (123 N), **Then** `unlocated`. Référence absente ou inconnue, longitude au-delà de 180 : **pas de fixture ImageIO possible** (constat CT-1 : l'écrivain ajoute `N`/`E`, remplace une référence inconnue par `E`, ramène la longitude à 180) ; ces cas sont couverts par T-Parse sur le parseur seul.
8. **Given** un JPEG sans GPS EXIF mais avec `exif:GPSLatitude` / `exif:GPSLongitude` dans un XMP intégré, **Then** `located` (constat CT-1). **Given** les deux, différents, **Then** la position EXIF.
6. **Given** une image que la passe ne peut pas lire (`image_status = unreadable`), **Then** statut `unreadable`, sans coordonnées.
7. **Given** un DNG et un JPEG d'un même couple, **Then** chacun a sa propre ligne, lue dans son propre fichier.

### User Story 2 - Remplissage automatique des photos déjà au catalogue (Priority: P1)

L'auteur installe la nouvelle version et ouvre Librairie. Après l'ouverture (rapide depuis la 084), la ligne d'état affiche la progression de lecture habituelle sur toutes les photos qui n'ont pas encore de ligne de position. Il continue à trier pendant ce temps.

**Acceptance Scenarios**:

1. **Given** une photo déjà lue (`src_meta` à jour, fichier inchangé, ligne `src_capture` présente) sans ligne de position, **Then** `photosNeedingKeywordRead` la rend.
2. **Given** la passe est allée au bout, **Then** chaque photo a une ligne de position, quel que soit son statut, et une nouvelle ouverture ne relit plus rien.
3. **Given** une photo `unlocated` ou `unreadable`, **Then** elle n'est pas relue à chaque ouverture. Seuls un fichier changé, « Réessayer » (`retryUnreadable`) et « Actualiser » (⌘R, `rereadAll`, 084) la relisent.
4. **Given** la relecture d'une photo inchangée, **Then** `src_keyword`, `src_tag`, `src_person`, `src_person_read`, `src_file_rating`, `src_capture` et toutes les tables `cull_` sont identiques avant et après (aux colonnes d'instant de lecture près, constat CT-4 de la 080).
5. Progression : état `keywordIndexing` et ligne d'état existants. Aucun texte nouveau.

### User Story 3 - Annulation et reprise (Priority: P1)

**Acceptance Scenarios**:

1. **Given** la passe est en cours, **When** l'auteur change de bibliothèque, lance « Actualiser » ou quitte, **Then** la passe s'arrête (mécanisme existant). Aucune transaction ne commence après l'annulation constatée.
2. **Given** une passe arrêtée, **When** la bibliothèque est rouverte, **Then** seules les photos sans ligne de position (ou changées) sont relues.
3. **Given** une passe arrêtée, **Then** aucune photo n'a de ligne de position sans la lecture `src_meta` et la ligne `src_capture` qui vont avec : même transaction.

### User Story 4 - Ligne de coordonnées dans l'inspecteur (Priority: P1)

**Acceptance Scenarios**:

1. **Given** la photo montrée est `located` (48.85837, 2.29448), **Then** une ligne apparaît sous la ligne d'info : « 48,85837° N, 2,29448° E » (fr), « 48.85837° N, 2.29448° E » (en).
2. **Given** latitude `-33.8688`, longitude `-74.006`, **Then** « 33,86880° S, 74,00600° O » (fr), « 33.86880° S, 74.00600° W » (en) : valeur absolue, cinq décimales, lettre du point cardinal.
3. **Given** la photo est `unlocated` ou `unreadable`, ou n'a pas encore de ligne, **Then** **aucune ligne** : ni texte, ni place réservée.
4. **Given** la photo n'a pas encore de ligne et la lecture la range ensuite `located`, **Then** la ligne apparaît sans changer de sélection (observation, comme la date de la 082).
5. **Given** la bibliothèque est hors ligne, **Then** la ligne s'affiche (elle vient du catalogue).
6. **Given** une photo montrée, **Then** le fichier n'est pas ouvert pour la position.

### User Story 5 - Ouvrir dans Plans (Priority: P1)

**Acceptance Scenarios**:

1. **Given** la ligne de coordonnées est affichée, **When** l'auteur clique dessus, **Then** Plans s'ouvre, centré sur la position, avec un repère.
2. **Given** le survol de la ligne, **Then** une aide « Ouvrir dans Plans » (en : « Open in Maps ») s'affiche et le curseur montre que la ligne est cliquable.
3. **Given** la langue de l'app est le français, **Then** l'URL envoyée à Plans porte des nombres avec un **point** décimal (`48.85837`), jamais une virgule.
4. **Given** VoiceOver, **Then** la ligne est un bouton dont le libellé donne les coordonnées et l'action.
5. **Given** aucune connexion réseau, **Then** le clic ouvre quand même Plans (ce que Plans montre alors ne dépend pas de l'app).

### Edge Cases

- **GIF et WebP** : leur date est déjà lue par une ouverture limitée aux propriétés (080, Q-A). La position est lue **dans les mêmes propriétés**, sans ouverture de plus. WebP n'a pas d'encodeur ImageIO : pas de test synthétique ; la mesure dira ce que contiennent les vrais fichiers.
- **PNG, TIFF, HEIC, DNG** : même lecture ImageIO. Constat CT-1 : ImageIO garde le GPS qu'il écrit en JPEG, PNG, TIFF, HEIC et GIF ; les fixtures de T-US1 couvrent ces cinq formats. DNG et WebP ne sont couverts que par la mesure.
- **Fixtures du sud et de l'ouest** : ImageIO n'écrit pas une valeur négative (elle revient `0`) ; une fixture s'écrit en valeur absolue avec `S` ou `W` (constat CT-1).
- **Couple DNG + JPEG** : la ligne est celle du membre montré (`shown`), comme la ligne d'info.
- **Changement rapide de sélection** : seule la photo montrée en dernier met à jour la ligne ; une réponse en retard est ignorée (garde de génération de la 082).
- **Retrait d'une bibliothèque, reconstruction de l'index** : `clearKeywordIndex` efface aussi `src_location` ; cascade sur `src_asset`.
- **Photo relocalisée** (008) : l'identifiant ne change pas, la ligne suit.
- **Volume** : une ligne courte par photo (environ 81 000 + 12 000). Pas d'index secondaire.
- **Vie privée** : la position reste dans le catalogue local. Elle ne quitte l'ordinateur que si l'auteur clique (vers Plans).

## Requirements *(mandatory)*

### Fonctionnel

- **FR-001** : nouvelle table `src_location`, migration `v25-src-location` :
  - `asset_id INTEGER PRIMARY KEY REFERENCES src_asset(id) ON DELETE CASCADE` ;
  - `status TEXT NOT NULL CHECK (status IN ('located', 'unlocated', 'unreadable'))` ;
  - `latitude REAL`, `longitude REAL` : non `NULL` si et seulement si `status = 'located'` (contrainte `CHECK`), et dans leurs bornes (contrainte `CHECK`).

  Aucune ligne n'est créée par la migration : l'absence de ligne signifie « pas encore lue ».
- **FR-002** : `photosNeedingKeywordRead` rend aussi les photos sans ligne `src_location` (même forme que `fetchPhotoIDsWithoutCapture`).
- **FR-003** : `PhotoKeywordRead` porte la position lue. `storeKeywordRead` range la ligne `src_location` **dans la même transaction** que `src_meta` et `src_capture`, une ligne pour **chaque** photo lue, quel que soit le statut.
- **FR-004** : la position est lue **dans les mêmes propriétés** que la date (`MetadataReader.capture(in:)` ou son voisin) : aucune ouverture de fichier de plus, y compris pour GIF et WebP.
- **FR-005** : `clearKeywordIndex` efface aussi `src_location`.
- **FR-006** : relecture de remplissage = chemin normal (FR-007a de la 080) : aucun drapeau, aucune branche.
- **FR-007** : lecture pour l'inspecteur et la mesure : `Catalog.observeLocation(forPhoto:onChange:)` (même modèle que `observeCaptureRead`) et `Catalog.locationSummary(inLibrary:) -> LocationSummary` (nombres `located`, `unlocated`, `unreadable`, sans ligne).
- **FR-008** : ligne de coordonnées sous la ligne d'info, selon US4, précédée de l'icône SF Symbols `mappin` (Q-C). Cinq décimales (environ 1 m), valeur absolue, séparateur décimal de la langue de l'app (`AppLocale`), point cardinal par `L10n`.
- **FR-009** : nouvelles clés `Localizable.xcstrings` (fr, en) :
  - `PreviewLocation.coordinates` : « %1$@ %2$@, %3$@ %4$@ » (nombre, point cardinal, nombre, point cardinal) ;
  - `PreviewLocation.north` / `.south` / `.east` / `.west` : « N », « S », « E », « O » (fr) ; « N », « S », « E », « W » (en) ;
  - `PreviewLocation.openInMaps` : « Ouvrir dans Plans » / « Open in Maps » (aide et libellé d'accessibilité).
- **FR-010** : clic → `NSWorkspace.shared.open` d'une URL Plans `maps://?ll=<lat>,<lon>&q=<lat>,<lon>`, nombres au format POSIX (point décimal, cinq décimales, signe `-`). Le libellé `q` est les coordonnées, jamais le nom du fichier (Q-A). Pas de `MapKit` importé, pas de droit réseau (constat CT-6 : depuis l'app sandboxée actuelle, `open` rend `true` et Plans se lance).
- **FR-011** : rien de cette slice n'écrit dans un fichier image, ni dans `cull_*`, `dk_*` ou `ai_*`.

### Architecture

- **FR-020** : `CullingCore` : `GPSPosition` (latitude, longitude ; constructeur validant, `0,0` refusé) et `LocationRead` (`located(GPSPosition)`, `unlocated`, `unreadable`), types purs, et `GPSPositionParser.read(gps:)` qui applique la règle à un dictionnaire de valeurs déjà extraites (sans ImageIO), dans un nouveau fichier `GPSPosition.swift`.
- **FR-021** : `CullingCore` : migration et accès à `src_location` dans un nouveau fichier `CatalogLocation.swift`. `CatalogKeywords.swift` (**486 lignes**) ne reçoit que l'appel d'écriture et l'union dans la condition de relecture ; si l'ajout le fait passer 500 lignes, la condition « sans ligne de date ou de position » est déplacée dans un helper de `CatalogLocation.swift`.
- **FR-022** : `CullingMedia` : `MetadataReader` (200 lignes) rend la position avec la date (`ImageKeywordResult`) ; les doubles de test qui ne la lisent pas rendent `nil`, et la photo reste « à relire » pour la position.
- **FR-023** : `MediaHubCulling` :
  - `PreviewController` (113 lignes) observe `src_location` de la photo montrée, à côté de `src_capture`, même garde de génération ;
  - `PreviewLocationLine` (dans `InspectorModels.swift`, 149 lignes) : texte affiché, libellé d'accessibilité et URL Plans, fonctions pures ;
  - `InspectorHeader` (358 lignes) : la ligne cliquable (bouton sans bordure, `LayoutMarker` `preview-location-line`) ;
  - l'ouverture passe par un ouvreur injectable (sonde de test), jamais par un appel direct dans la vue ;
  - `AppModel` ne reçoit rien.

## Tests

### Caractérisation d'abord (sur le code actuel, avant toute modification de `Sources/`)

Ces tests décrivent le comportement existant sur lequel la slice s'appuie. Ils passent **avant** l'implémentation et restent verts après. Ceux qui existent déjà sont rattachés, pas dupliqués ; correspondance dans `verification.md`.

- **CT-1 Lecture GPS par ImageIO** : sur des images synthétiques écrites par `CGImageDestination` avec un dictionnaire GPS (JPEG, PNG, TIFF, HEIC ; GIF si ImageIO l'écrit), `CGImageSourceCopyPropertiesAtIndex` rend `Latitude` et `Longitude` sans signe, et les références telles qu'écrites. Fixe, par format : présence du dictionnaire, type des valeurs (`Double` ou `NSNumber`), précision rendue, comportement avec une valeur négative écrite (ImageIO la garde-t-il signée ?). Complète `CaptureMetadataTests`, sans second montage de fixtures.
- **CT-2 Écritures autorisées et position** : après une écriture de note (`RatingFileWrite`), de mots-clés (`KeywordFileWrite.prepare`) ou d'étiquette de choix (`PickLabelFile.write`, JPEG), le dictionnaire GPS relu est identique. JPEG, PNG, TIFF, HEIC simple. **Si une écriture perd la position, la slice s'arrête et l'auteur est prévenu** : ce serait un défaut des écritures existantes, hors de cette slice.
- **CT-3 Règle « une fois »** : rattachement des tests de la 080 (`testTheBackfillReadsEveryPhotoOnceThroughTheNormalPathThenNothing`, `testAPhotoWithoutADateReadNeedsReadingOnceAndOnlyOnce`) et du test « Actualiser relit tout » de la 084 (T-Reread).
- **CT-4 Relecture sans effet de bord** : rattachement du CT-4 de la 080, étendu à `src_capture` : relire une photo inchangée laisse sa ligne de date identique.
- **CT-5 Annulation** : rattachement du CT-5 de la 080.
- **CT-6 Ouverture d'une URL `maps://` sans droit réseau** : essai manuel unique, consigné dans `verification.md` avant le code : depuis l'app sandboxée actuelle (bundle isolé, `./Scripts/run-app.sh --isolated`, appel temporaire non commité), `NSWorkspace.shared.open(maps://?ll=48.85837,2.29448&q=48.85837,2.29448)` ouvre Plans avec un repère. Le même essai fixe le libellé que Plans affiche pour `q` (Q-A).
- **CT-7 Inspecteur** : rattachement du CT-1 de la 082 (découpage de la ligne d'info) et des tests de mise en page de l'en-tête (`preview-info-line`) : la ligne d'info ne change pas.

### Tests de la slice

- **T-Parse** : `GPSPositionParser` : les cinq scénarios de l'US1, plus bornes exactes (90, -90, 180, -180 acceptés ; 90.000001 refusé), `NaN`, infini, référence en minuscules, référence de plus d'un caractère, `0,0` refusé, `0,x` et `x,0` acceptés.
- **T-US1** : scénarios 1 à 7 par format pour lequel CT-1 a montré qu'une fixture synthétique porte le GPS.
- **T-US2** : remplissage d'un catalogue v24 migré : une ligne par photo à la fin ; seconde passe vide ; `unlocated` et `unreadable` non relues ; ⌘R les relit.
- **T-US3** : passe annulée puis reprise : seules les photos sans ligne sont relues ; jamais de `src_location` sans `src_meta`.
- **T-US4-fichier** : fichier changé, position remplacée, y compris vers `unlocated`.
- **T-Migration** : v25 sur un catalogue v24 existant, sans perte ; `CHECK` refuse `located` sans coordonnées, `unlocated` avec coordonnées, latitude 91.
- **T-Effacement** : `clearKeywordIndex` et la suppression d'une photo effacent sa ligne.
- **T-Line** : `PreviewLocationLine` : texte fr et en, quatre quadrants, cinq décimales, arrondi (`48.858374` → `48,85837`, `48.858375` → règle d'arrondi fixée par le test), rien pour `unlocated`, `unreadable`, pas de ligne.
- **T-URL** : URL en langue française : point décimal, signe `-`, cinq décimales ; aucun séparateur de milliers.
- **T-Open** : clic sur la ligne → la sonde reçoit l'URL attendue, une fois.
- **T-Observe** : photo montrée sans ligne, puis la lecture range une position : la ligne apparaît ; changement de photo : l'ancien abonnement s'arrête, une réponse en retard est ignorée.
- **T-NoFile** : montrer une photo n'ouvre pas le fichier pour la position.
- **T-Layout** : photo `located` : `preview-location-line` sous `preview-info-line`, sans chevauchement ; photo sans position : pas de marqueur, hauteur de l'en-tête inchangée par rapport à aujourd'hui.
- **T-L10n** : clés nouvelles en fr et en ; aucun littéral français (scanner existant).
- **T-Entitlements** : le fichier `.entitlements` ne contient aucune clé `network` (garde contre un ajout futur sans décision).
- **T-Non-régression** : mots-clés (003), personnes (006), note lue (019, 072), date (080 à 083), ouverture rapide (084), couples : inchangés et verts.

## Success Criteria *(mandatory)*

- **SC-001** : CT-1 à CT-7 écrits (ou rattachés) et verts sur le code actuel, constat CT-6 consigné, **avant** le premier changement de `Sources/`. Les constats de CT-1 sont reportés dans cette spec (règle et Edge Cases) avant l'implémentation.
- **SC-002** : mutations détectées : ligne écrite seulement pour `located` (seconde passe non vide, T-US2) ; signe de la référence ignoré (T-Parse) ; `0,0` accepté (T-Parse) ; position rangée hors de la transaction de `src_meta` (T-US3) ; URL formatée avec la langue de l'app (T-URL) ; abonnement non relancé au changement de photo (T-Observe).
- **SC-003** : aucun fichier de `FilterCriteria`, `CollectionRule`, des couples, ni le `.entitlements` ne change.
- **SC-004** : `./Scripts/test.sh full` vert.
- **SC-005** : **mesure sur les bibliothèques réelles**, consignée dans `verification.md`, faite comme celle de la 080 (copie du catalogue, vrai `KeywordIndexer`, dossiers seulement lus) :
  - pour **Librairie** et **Librairie_Amateur** : nombre de photos **avec position** (`located`) et **sans position** (`unlocated`), `unreadable`, et sans ligne ;
  - la même répartition **par format** (extension) ;
  - parmi les `unlocated`, combien ont un dictionnaire GPS **rejeté** par la règle, par motif : `0,0`, référence absente ou inconnue, hors bornes (pour juger la règle sur de vrais fichiers) ;
  - parmi les `located`, combien portent `GPSStatus = V` (Q-B) ;
  - parmi les `located`, combien n'ont la position que dans le XMP intégré (pas de GPS EXIF), si la mesure peut le distinguer sans coût excessif ;
  - durée du remplissage initial (ordre de grandeur, une machine, un disque) ;
  - avant et après le remplissage, les avertissements de lecture (personnes non lues, lecture des personnes incomplète, IPTC potentiellement non lus) et la répartition `src_capture` : une relecture de fichiers inchangés ne doit rien changer ; tout écart est expliqué.
- **SC-006** : validation manuelle par l'auteur : ouverture de Librairie après mise à jour, progression visible, tri possible pendant la passe ; une photo avec position (ligne, clic, Plans au bon endroit) ; une photo sans position (aucune ligne) ; un couple DNG + JPEG ; bibliothèque hors ligne si possible ; anglais (`CULLING_FORCE_LANGUAGE=en`).

## Hors périmètre

- **Carte intégrée** (MapKit, droit `network.client`) : slice 086, décidée par l'auteur après usage (Q1). Si elle se fait : carte masquée sans position (Q3).
- Nom du lieu (géocodage inverse), filtre ou collection par lieu, carte de la bibliothèque.
- Altitude (Q4), cap, horodatage GPS.
- Lecture de la position dans le XMP ou la base digiKam.
- Copie des coordonnées dans le presse-papiers (petit ajout possible plus tard).
- Position dans la visionneuse plein écran ou la comparaison.

## Décisions de l'auteur (2026-12-17)

- **Q1** : pas d'accès réseau pour l'instant. Clic « Ouvrir dans Plans » dans la 085, sur la ligne de coordonnées. La 086 sera décidée après quelques jours d'usage.
- **Q2** : `0,0` vaut position absente.
- **Q3** : si la 086 se fait, carte masquée quand la photo n'a pas de position.
- **Q4** : pas d'altitude.
- Découpage : 085 (position en base, ligne, Plans), puis 086 éventuelle (carte).

## Décisions de l'auteur sur la spec (2026-12-17)

- **Q-A** : les coordonnées comme libellé du repère dans Plans.
- **Q-B** : `GPSStatus = V` ignoré pour l'instant ; la mesure de fin de slice donne le nombre de photos concernées.
- **Q-C** : ligne à part sous la ligne d'info, avec l'icône `mappin`.
- Ligne 85 ajoutée dans `specs/README.md`.
