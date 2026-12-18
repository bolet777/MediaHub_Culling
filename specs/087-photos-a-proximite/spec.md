# Feature Specification: Filtre « Photos du même lieu » (autour d'une photo)

**Feature Branch**: `087-photos-a-proximite` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-17

**Status**: Spec validée par l'auteur le 2026-12-17 (Q1 à Q5 tranchées, voir « Décisions de l'auteur sur la spec »). Caractérisation faite le 2026-12-17 : CT-1 à CT-7 verts sur le code actuel, CT-1 vérifié par deux mutations ([verification.md](verification.md)). **Implémentée le 2026-12-17** ; passe complète verte (2 621 réussis, 88 sautés, 0 échec) ; 6 mutations détectées ; mesure SC-004 faite. **Validée manuellement par l'auteur le 2026-12-17 (SC-005).**

**Numéro** : 086 reste réservé à la carte intégrée éventuelle (085, Q1).

**Input**: investigation du 2026-12-17 (« Mer en Bretagne, avec de belles lumières, entre 2022 et 2025 »), validée par l'auteur le même jour. Première slice (1/3) du filtre par lieu : « autour de cette photo ». Suivront les régions embarquées (2) et le découpage de la phrase en critères (3). Décisions de l'auteur du 2026-12-17 :

- action sur la ligne de coordonnées de l'inspecteur (085), nommée « Photos du même lieu » (Q3) ;
- quelques rayons fixes (1, 10 et 50 km), pas de saisie libre ;
- combiné aux autres filtres par ET, comme la date ; photos sans GPS exclues, leur nombre affiché ;
- ajouter le test qui combine filtre de date et recherche sémantique (manque relevé par l'investigation) ;
- collections intelligentes : pas dans cette slice.

## Principe

L'auteur regarde une photo prise en Bretagne. Sur la ligne « 48,35° N, 4,48° W » de l'inspecteur, il choisit « Photos du même lieu › 10 km ». La grille ne garde que les photos prises à 10 km au plus de ce point, dans la vue courante, combinées aux autres filtres (date, décisions, étoiles…) et à la recherche par contenu, qui classe la vue filtrée.

- **Position utilisée** : `src_location` (085), jamais le fichier. Rien d'autre : ni dossier, ni nom, ni mot-clé.
- **Centre** : la position de la photo **au moment du geste**, figée dans le critère (latitude, longitude), avec le nom de fichier de la photo pour l'affichage. Le critère ne suit pas la photo : si sa position change ensuite, le centre reste.
- **Distance** : orthodromique (formule de haversine, rayon terrestre moyen 6 371,0088 km), **bornes incluses** (`distance <= rayon`).
- **Rayons** : 1, 10 et 50 km, fixes. Le kilomètre est l'unité en fr **et** en en (pas de miles).
- **Photos sans position** (`unlocated`, `unreadable`, pas encore lues) : exclues dès que le critère est posé, **et comptées**, comme la date (081, US3).
- **Combinaison** : ET avec les autres critères, après la portée (slice 024). La recherche par contenu et la recherche de photos semblables classent la vue filtrée, lieu compris.

Mesure de l'investigation (catalogue réel, copie en lecture seule, 2026-12-17) : Librairie **39 390 photos avec position sur 81 102 (48,6 %)**, mais **83 à 95 % par an de 2022 à 2026** ; Librairie_Amateur **453 sur 12 374 (3,7 %)**. Le filtre sert surtout aux photos récentes de Librairie.

Ce qui ne change pas :

- `src_location`, la passe de lecture, la migration v25 (085) ;
- l'ouverture dans Plans au clic sur la ligne (085) ;
- les collections intelligentes v1, v2 et v3 : aucune règle nouvelle, jamais réécrites ;
- aucune écriture dans un fichier image ; aucun droit réseau.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Photos à 10 km d'une photo (Priority: P1)

L'auteur sélectionne une photo géolocalisée. Dans l'inspecteur, à droite de la ligne de coordonnées, un bouton-menu « Photos du même lieu » propose « 1 km », « 10 km », « 50 km ». Il choisit « 10 km ». La grille montre les photos à 10 km au plus. Une chip « À 10 km de IMG_4821.jpg » apparaît dans la barre.

**Independent Test**: test de `LibraryProjection` avec des positions fixées, puis test de modèle (`AppModel`) qui pose le critère depuis l'action et lit la grille.

**Acceptance Scenarios**:

1. **Given** des photos à 0, 9,99, 10,00 (à 1 m près, sous la borne) et 10,02 km du centre, **When** le rayon 10 km est appliqué, **Then** seules les trois premières restent (borne incluse).
2. **Given** la photo de référence elle-même est dans la vue, **Then** elle reste (distance 0).
3. **Given** le critère est combiné avec « Conserver » et un intervalle de dates, **Then** une photo doit satisfaire les trois (ET).
4. **Given** la vue est une collection, une personne ou un dossier `AAAA/MM`, **Then** le critère agit **dans** cette portée, comme les autres filtres.
5. **Given** un couple DNG + JPEG dont un seul membre a une position dans le rayon (l'autre sans position), **Then** le couple n'est pas une entrée et le membre retenu apparaît seul : même règle que pour les autres filtres (`BrowsePublication`).
6. **Given** deux points de part et d'autre de l'antiméridien (179,99° E et 179,99° W, même latitude), **Then** leur distance est celle du petit arc (environ 2 km à l'équateur), pas celle du tour du monde.

### User Story 2 - Changer de rayon ou de centre (Priority: P1)

**Acceptance Scenarios**:

1. **Given** le critère 10 km est posé, **When** l'auteur choisit « 50 km » dans le menu de la chip, **Then** le rayon change, le centre reste.
2. **Given** le critère est posé, **When** l'auteur choisit « Photos du même lieu » sur une **autre** photo, **Then** le nouveau centre **remplace** l'ancien (un seul critère de lieu à la fois).
3. **Given** la photo affichée dans l'inspecteur n'a pas de position (pas de ligne de coordonnées), **Then** l'action n'existe pas.

### User Story 3 - Photos sans position, comptées (Priority: P1)

**Acceptance Scenarios**:

1. **Given** le critère est posé et 312 photos de la vue n'ont pas de position, **Then** l'aide de la chip dit (pas de section dans le panneau, Q4) « 312 photos sans position GPS, exclues ». Le nombre porte sur la vue **avant** le critère de lieu (portée et autres critères appliqués), comme la date.
2. **Given** des photos ne sont pas encore lues pour leur position, **Then** elles sont exclues et comptées à part : « dont 58 pas encore lues ». Le nombre baisse pendant la lecture, sans action.
3. **Given** toutes les photos de la vue ont une position, **Then** aucun message.
4. **Given** le critère n'est pas posé, **Then** aucun message, aucune lecture des positions de la bibliothèque.
5. Pluriels par les variantes du catalogue (fr et en), via `L10n`.

### User Story 4 - Retirer le filtre (Priority: P1)

**Acceptance Scenarios**:

1. **Given** le critère est posé, **When** l'auteur clique la croix de la chip (ou « Retirer » dans son menu), **Then** le critère de lieu disparaît seul ; les autres restent.
2. **Given** le critère est posé, **When** l'auteur ouvre le panneau « Filtrer les photos », change un autre critère et clique « Appliquer », **Then** le critère de lieu est **conservé** (le brouillon ne l'écrase pas, comme le nom de fichier aujourd'hui).
3. **Given** l'auteur change de bibliothèque, **Then** le critère de lieu suit la règle actuelle des autres filtres à ce changement (caractérisée par CT-2).

### User Story 5 - Avec la recherche par contenu (Priority: P1)

**Acceptance Scenarios**:

1. **Given** une recherche par contenu « la mer » est active, **When** le critère 50 km est posé, **Then** le classement porte sur la vue filtrée, lieu compris ; le texte, le vecteur de requête et l'ordre relatif des photos restantes ne changent pas.
2. **Given** le critère est retiré, **Then** le classement revient sur la vue entière, même vecteur.
3. Même comportement avec un filtre de **date** (test demandé par l'auteur : CT-1, sur le code actuel).

### User Story 6 - Pas de collection intelligente (Priority: P2)

**Acceptance Scenarios**:

1. **Given** le critère de lieu est posé (seul ou avec d'autres), **Then** « Enregistrer comme collection intelligente… » n'enregistre rien et explique pourquoi : bouton inactif, aide courte (Q5).
2. **Given** le critère est retiré, **Then** l'enregistrement redevient possible pour les autres critères, comme avant.
3. **Given** une recherche par contenu est active avec le critère de lieu, **Then** « Enregistrer comme collection… » (collection **manuelle** des résultats affichés, 079) reste disponible : il enregistre ce que la grille montre.

### Edge Cases

- **Photo de référence retirée** de la bibliothèque après le geste : le critère reste (centre figé) ; la chip garde le nom enregistré.
- **Position de la photo de référence relue et changée** : le centre ne bouge pas (figé au geste).
- **Rayon vide** (aucune photo) : grille vide avec le message existant « aucune photo ne correspond », et le message des photos sans position s'il y en a.
- **Positions identiques** (rafale) : toutes à distance 0, toutes retenues.
- **Coordonnées affichées** : l'aide de la chip montre le centre au format de la ligne de 085 (`PreviewLocationLine`), langue suivant `AppLocale`.
- **Langue** : « 10 km » formaté par `AppLocale` (chiffres) ; l'unité reste « km » en fr et en en.
- **Volume** : au plus 81 102 calculs de distance par recalcul de la grille, sur les seules photos qui passent les autres critères (environ 39 000 positions dans Librairie). Mesuré (SC-004).
- **Recherche de photos semblables** active : elle classe la vue filtrée, lieu compris, comme pour les autres filtres.

## Requirements *(mandatory)*

### Fonctionnel

- **FR-001** : `FilterCriteria` reçoit `nearby: NearbyArea?`. `NearbyArea` (dans `CullingCore`) : `center: GPSPosition`, `radius: NearbyRadius` (`enum` à trois cas : `km1`, `km10`, `km50`, valeur en mètres), `referenceName: String` (nom de fichier pour l'affichage, sans effet sur le calcul). `admits(_ position: GPSPosition) -> Bool` : haversine, `<=`.
- **FR-002** : `FilterCriteria.matches` reçoit la position par une fonction (`position: () -> GPSPosition?`), appelée seulement si le critère est posé, comme la date. Une photo sans position ne satisfait jamais le critère. `isEmpty` en tient compte. `isSavable` est **faux** dès que `nearby` est posé (aucune règle ne sait l'écrire). `isKeywordOnly` en tient compte.
- **FR-003** : **Action** : dans l'inspecteur, sur la ligne de coordonnées (085), un bouton-menu « Photos du même lieu » (icône, aide et libellé d'accessibilité), dont le rayon est un sous-menu (Q3), **à côté** du bouton qui ouvre Plans, sans le remplacer. Trois entrées : 1, 10, 50 km. Atteignable au clavier. Absent quand la ligne est absente.
- **FR-004** : le geste pose `nearby` avec la position **affichée** (celle de `PreviewController.location`, lue dans le catalogue) et le nom du fichier de la photo. Il remplace un critère de lieu existant. Il ne touche à aucun autre critère.
- **FR-005** : chip `.nearby` dans la rangée de chips, **après** « Date », avant « Contenu ». Titre : « À 10 km de IMG_4821.jpg » (Q1). Croix : retire le critère. Menu de la chip : les trois rayons (le courant coché) et « Retirer » (Q2). Aide : coordonnées du centre et nombre de photos sans position.
- **FR-006** : nombre de photos sans position (US3) : calculé sur la vue avant le critère de lieu, avec « pas encore lues » à part. Textes nouveaux dans `Localizable.xcstrings`, fr et en, pluriels compris.
- **FR-007** : `FilterDraft` ne porte pas le critère de lieu ; `replacingFields(of:)` le conserve (comme le nom). « Appliquer » ne l'efface jamais.
- **FR-008** : collections intelligentes : `combinationToSave` (ou `canSaveCollection`) refuse dès que le critère de lieu est posé : bouton présent mais **inactif**, avec une aide courte qui le dit (Q5). Aucun changement de `CollectionRule`, de ses versions ni de son encodage.
- **FR-009** : aucune écriture dans un fichier image, ni dans `src_*`, `dk_*`, `ai_*`, `cull_*`. Le critère vit en mémoire, comme les autres filtres de la barre.

### Architecture

- **FR-010** : `CullingCore` : `NearbyArea`, `NearbyRadius` et la distance dans un nouveau fichier `NearbyArea.swift` ; le critère dans `FilterCriteria` (216 lignes). Lecture des positions d'une bibliothèque : `Catalog.observeLocations(inLibrary:)` dans `CatalogLocation.swift` (137 lignes), qui livre un `LocationSnapshot` (`positions: [Int64: GPSPosition]`, `readWithoutPosition: Set<Int64>`), sur le modèle d'`observeCaptureDays`.
- **FR-011** : `MediaHubCulling` : un petit type `LocationFilterSource` (nouveau fichier), copie du modèle de `CaptureDayFilterSource` (081) : observation **seulement pendant que le critère est posé**, lecture hors du thread principal, livrée sur lui. `LocationStats.measure` (sans position, pas encore lues) dans le même fichier. `AppModel` (5 086 lignes) ne reçoit que l'abonnement, le geste et le passage de l'instantané à la projection.
- **FR-012** : `LibraryProjection.Input` reçoit `locations: LocationSnapshot?` ; le critère de lieu s'applique **après** les autres critères et **avant ou avec** la date, de sorte que chaque nombre « exclues » porte sur la vue avant son propre critère (règle détaillée et testée : T-Count). La projection reste sans état et sans effet (063).
- **FR-013** : **taille des fichiers** : `FilterBar.swift` (1 256 lignes) ne reçoit que le cas de chip et l'appel de son menu ; le menu et les textes vont dans un nouveau `FilterNearbyChip.swift`. Le bouton-menu de l'inspecteur va dans un nouveau `PreviewSameLocationMenu.swift` (nom suivant Q3) ; `InspectorHeader.swift` (407 lignes) ne reçoit que son placement.

## Tests

### Caractérisation d'abord (sur le code actuel, avant toute modification de `Sources/`)

- **CT-1 Date + recherche par contenu** (demandé par l'auteur) : bibliothèque de test, jours posés par `writeKeywordRead`, recherche par contenu déterministe (`attachDeterministicContentSearch`). Un intervalle de dates est appliqué pendant la recherche : les entrées classées sont exactement celles de la vue filtrée (photos hors intervalle **et** sans date exclues), dans l'ordre relatif du classement d'avant ; `coverage.entriesInView == browseEntries.count` ; vecteur de requête et texte inchangés. Retrait du critère : classement d'origine, même vecteur. Même test dans l'autre sens (date posée **avant** la recherche).
- **CT-2 Changement de bibliothèque** : ce que deviennent les filtres appliqués (dont la date) quand la bibliothèque change. Fixe la règle que le lieu suivra (US4.3).
- **CT-3 « Appliquer » conserve ce que le brouillon ne porte pas** : le nom de fichier posé reste après « Appliquer » du panneau.
- **CT-4 Enregistrement** : `combinationToSave` non nul pour chaque critère enregistrable seul (décision, étoiles, mot-clé, nom, format, date) ; `canSaveCollection` faux et aide `smartCollectionBlocked` pendant une recherche par contenu. Encodages v1, v2, v3 figés octet pour octet (tests existants de 081, vérifiés verts).
- **CT-5 Chips** : ordre et retrait individuel des chips existantes, `captureDays`, `content` et `similarPhoto` compris.
- **CT-6 Ligne de coordonnées** : marqueur `preview-location-line`, texte, libellé d'accessibilité, clic qui demande l'ouverture de Plans avec l'URL de 085 ; absente sans position. Le bouton-menu ne doit rien en changer.
- **CT-7 Couples** : un couple dont un seul membre passe un critère (date) n'est pas une entrée ; le membre retenu apparaît seul.

### Tests de la slice

- **T-Distance** : haversine sur des points de référence (Paris–Brest ≈ 505 km à 1 km près, deux points à 1 m), antiméridien, mêmes points (0), bornes 1/10/50 km incluses à 1 m près de part et d'autre.
- **T-Match** : `FilterCriteria.matches` avec et sans critère ; photo sans position exclue ; la fonction de position n'est pas appelée sans critère ; `isSavable` faux avec le critère.
- **T-US1** à **T-US6** : modèle (`AppModel`) avec un catalogue de test où les positions sont posées par `writeKeywordRead` (085).
- **T-Count** : « sans position » et « pas encore lues » sur la vue avant le critère de lieu ; avec date **et** lieu posés, chaque nombre porte sur la vue avant son propre critère ; mise à jour quand une lecture range une position.
- **T-Observation** : aucune observation des positions sans critère ; une pendant qu'il est posé ; arrêt quand il est retiré.
- **T-Combo** : US5 avec le lieu (même forme que CT-1).
- **T-UI** : bouton-menu présent à côté de la ligne de coordonnées, absent sans position ; trois entrées ; chip après « Date » ; marqueurs de mise en page ; textes en fr et en en.
- **T-L10n** : clés nouvelles présentes en fr et en en, pluriels compris ; aucun littéral français dans le code (scanner existant).
- **T-Non-régression** : filtres (024), date (081, 083), collections (004, 005, 011, 027, 079), recherche par contenu (046), photos semblables, position (085), inchangés et verts.

## Success Criteria *(mandatory)*

- **SC-001** : CT-1 à CT-7 écrits et verts sur le code actuel, avant le premier changement de `Sources/`.
- **SC-002** : mutations détectées : borne du rayon exclue (`<` au lieu de `<=`, T-Distance) ; distance sans haversine (degrés comparés directement, T-Distance antiméridien et Paris–Brest) ; photo sans position incluse (T-US3) ; « Appliquer » efface le lieu (T-US4.2) ; nombre compté après le critère (T-Count) ; collection intelligente enregistrée avec le lieu (T-US6).
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : sur Librairie (81 102 photos), poser, changer de rayon et retirer le critère ne fait pas sentir de ralentissement de la grille ; temps de recalcul de la projection avant et après, consigné dans `verification.md`.
- **SC-005** : validation manuelle par l'auteur, distincte des tests : action depuis une photo du Québec (2024), trois rayons, combinaison avec un intervalle de dates et une recherche par contenu, nombre de photos sans position, retrait par la chip, « Appliquer » du panneau qui garde le lieu, enregistrement intelligent refusé avec son explication.

## Hors périmètre

- Collections intelligentes avec un lieu (règle v4) : slice éventuelle après les régions.
- Régions embarquées (Bretagne, Provence, Québec…) : slice suivante.
- Découpage d'une phrase en critères (texte, lieu, dates) : slice d'après.
- Rayon saisi librement, zone dessinée, carte (086 éventuelle).
- Tri de la grille par distance.
- Centre pris ailleurs que sur une photo (adresse, coordonnées saisies).

## Décisions de l'auteur sur la spec (2026-12-17)

- **Q1** : titre de la chip « À 10 km de IMG_4821.jpg » (nom du fichier de référence ; coordonnées dans l'aide).
- **Q2** : menu sur la chip (1, 10, 50 km, « Retirer »).
- **Q3** : l'action s'appelle **« Photos du même lieu »**, le rayon en sous-menu (1, 10, 50 km). On évite « proximité », déjà pris par la recherche par contenu.
- **Q4** : pas de section « Lieu » dans le panneau des filtres.
- **Q5** : « Enregistrer comme collection intelligente… » présent mais inactif, avec une explication courte.
- Slice 2 (régions) : **en attente**, décidée après quelques jours d'usage de la 087 ; si elle se fait, petite liste de régions embarquée.
