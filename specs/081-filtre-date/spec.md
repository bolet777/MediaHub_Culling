# Feature Specification: Filtre par date de prise de vue

**Feature Branch**: `081-filtre-date` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-16

**Status**: Spec validée par l'auteur le 2026-12-16 (Q1, Q2, Q3 : propositions retenues). Implémentée le 2026-12-16 ; validée manuellement par l'auteur le 2026-12-17 (SC-005). [Vérification](verification.md).

**Préalable** : le test instable de la 079 (`ContentSearchToCollectionTests.testWeakBannerBlocksOnlyWhileItHidesTheResults`) est corrigé dans sa session séparée **avant** l'implémentation de cette slice (décision de l'auteur du 2026-12-16).

**Input**: demande de l'auteur du 2026-12-16 : filtrer les photos par date ou par intervalle de dates. Seconde slice (2/2) : la [080](../080-date-prise-de-vue/spec.md) a mis le jour de prise de vue en base (`src_capture`). Décision du 2026-12-16 : **pas de repli** sur le dossier `AAAA/MM` pour les photos sans date EXIF.

## Principe

Le filtre « Date » apporte ce que l'arborescence `AAAA/MM` ne fait pas : un intervalle qui traverse plusieurs dossiers, combiné aux autres filtres (décisions, étoiles, mot-clé, nom, format), et enregistrable comme collection intelligente.

- **Date utilisée** : le jour de prise de vue de `src_capture` (EXIF, jour civil tel qu'écrit, sans fuseau). Rien d'autre : ni date du fichier, ni dossier.
- **Photos sans date** : exclues du résultat dès qu'un critère de date est posé, et **leur nombre est affiché** (décision Q1 de la 080).
- **Intervalle** : « du … au … », bornes incluses, au jour près. Une seule borne remplie : ce jour-là.
- **Combinaison** : ET avec les autres critères, comme tous les filtres de la slice 024.

Ce qui ne change pas :

- `src_capture`, la passe de lecture, la migration v24 (slice 080) ;
- l'arborescence `AAAA/MM` et la portée « période » (slice 007) ;
- les collections intelligentes v1 et v2 : jamais réécrites ;
- aucune écriture dans un fichier image.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Filtrer sur un intervalle qui traverse plusieurs dossiers (Priority: P1)

L'auteur veut les photos d'un voyage du 28 juillet au 9 août 2024. Les fichiers sont rangés dans `2024/07` et `2024/08`. Il ouvre « Filtrer les photos », déplie « Autres filtres », saisit « du 28/07/2024 au 09/08/2024 » et clique « Appliquer ». La grille montre les photos prises ces jours-là, des deux dossiers. Une chip « 28 juil. – 9 août 2024 » apparaît dans la barre.

**Independent Test**: test de `LibraryProjection` avec des photos et des jours fixés, puis test de modèle (`AppModel`) qui applique un brouillon et lit la grille.

**Acceptance Scenarios**:

1. **Given** des photos datées du 27/07, du 28/07, du 09/08 et du 10/08/2024, **When** l'intervalle 28/07 → 09/08 est appliqué, **Then** seules les photos du 28/07 et du 09/08 restent (bornes incluses).
2. **Given** une photo prise le 28/07 à 23 h 41 avec un décalage `+09:00` écrit dans l'EXIF, **Then** elle est du 28/07 (jour écrit, slice 080).
3. **Given** le filtre de date est combiné avec « Conserver » et « ★★★ et plus », **Then** une photo doit satisfaire les trois critères (ET).
4. **Given** la vue est un dossier `2024/07` de l'arborescence, **Then** le filtre agit **dans** ce dossier, comme les autres filtres (portée puis filtres, slice 024).
5. **Given** un couple DNG + JPEG dont les deux membres sont dans l'intervalle, **Then** il reste une entrée. Si un seul membre a une date dans l'intervalle (l'autre sans date ou hors intervalle), le couple n'est pas une entrée et le membre retenu apparaît seul : même règle que pour les autres filtres (`BrowsePublication`).

### User Story 2 - Un seul jour (Priority: P1)

**Acceptance Scenarios**:

1. **Given** seul « du » est rempli (17/03/2024), **When** le filtre est appliqué, **Then** seules les photos du 17/03/2024 restent, et la chip dit « 17 mars 2024 ».
2. **Given** seul « au » est rempli, **Then** même règle : ce jour-là.
3. **Given** « du » et « au » sont le même jour, **Then** même résultat, même chip.

### User Story 3 - Photos sans date, comptées (Priority: P1)

**Acceptance Scenarios**:

1. **Given** un critère de date est posé et 312 photos de la vue n'ont pas de date, **Then** la section « Autres filtres » et l'aide de la chip disent « 312 photos sans date de prise de vue, exclues ». Le nombre porte sur la vue **avant** le critère de date (portée et autres critères appliqués).
2. **Given** des photos ne sont pas encore lues pour leur date (remplissage de la 080 en cours ou interrompu), **Then** elles sont exclues aussi, et comptées à part : « dont 58 852 pas encore lues ». Le nombre baisse pendant la lecture, sans action de la personne.
3. **Given** aucune photo de la vue n'est sans date, **Then** aucun message.
4. **Given** aucun critère de date n'est posé, **Then** aucun message : les photos sans date sont affichées normalement.
5. Les nombres utilisent les variantes de pluriel du catalogue (fr et en), via `L10n`.

### User Story 4 - Enregistrer comme collection intelligente (règle v3) (Priority: P1)

**Acceptance Scenarios**:

1. **Given** un filtre de date seul, ou combiné à d'autres critères, **When** l'auteur l'enregistre comme collection intelligente, **Then** la règle est écrite en **version 3**, avec les dates **absolues**.
2. **Given** des critères **sans** date, **Then** la règle reste écrite en version 2 (ou en version 1 pour un mot-clé seul), exactement comme aujourd'hui : un octet près.
3. **Given** une collection v3 est ouverte, **Then** sa grille et son nombre dans la barre latérale suivent la règle, photos sans date exclues.
4. **Given** une collection v2 existante, **Then** elle est lue, évaluée et affichée comme avant ; elle n'est jamais réécrite en v3.
5. **Given** une règle v3 mal formée (date invalide, bornes inversées, champ inconnu, clé en plus), **Then** elle est « non reconnue » : conservée, jamais évaluée, jamais réécrite (règle actuelle).
6. **Given** la collection v3 est décrite à l'écran (titre d'aide, panneau de la règle), **Then** la date y apparaît comme dans la chip.

### User Story 5 - Retirer le filtre (Priority: P2)

**Acceptance Scenarios**:

1. **Given** le filtre de date est appliqué, **When** l'auteur clique la croix de la chip, **Then** le critère de date disparaît seul ; les autres restent.
2. **Given** le panneau est ouvert, **When** l'auteur efface les deux bornes et applique, **Then** plus de critère de date.

### Edge Cases

- **Bornes inversées** (« du 09/08 au 28/07 ») : échangées à l'application, sans message (décision Q3).
- **Photo sans date dans une collection manuelle ou une portée « période »** : la portée ne change pas ; le filtre de date l'exclut comme ailleurs.
- **Intervalle vide** (aucune photo) : grille vide avec le message existant « aucune photo ne correspond », et le message des photos sans date s'il y en a.
- **Recherche par contenu active** (slice 046) : le classement porte sur la vue filtrée, date comprise, comme pour les autres filtres.
- **Changement de fichier** : si la date d'une photo change à la relecture, la grille se met à jour comme pour une note ou un mot-clé changé.
- **Langue** : les dates affichées suivent `AppLocale` (fr : « 17 mars 2024 », en : « Mar 17, 2024 ») ; aucun format écrit en dur.
- **Fuseau** : le jour affiché et comparé est le jour civil rangé ; la conversion vers et depuis le sélecteur de date utilise un calendrier grégorien en UTC fixe, jamais le fuseau de l'ordinateur, pour qu'un jour ne glisse jamais d'une case.
- **Volume** : 81 102 comparaisons de jours en mémoire par recalcul de la grille. Négligeable devant le reste de la projection.

## Requirements *(mandatory)*

### Fonctionnel

- **FR-001** : `FilterCriteria` reçoit `captureDays: CaptureDayRange?`. `CaptureDayRange` (dans `CullingCore`) a deux bornes `CaptureDay` incluses, `from <= to` garanti par construction, et un constructeur à une borne (un jour).
- **FR-002** : `FilterCriteria.matches` reçoit le jour de la photo par une fonction (`captureDay: () -> CaptureDay?`), appelée seulement si un critère de date est posé, comme `note`. Une photo sans jour ne satisfait jamais un critère de date. `isEmpty`, `isSavable` et `isKeywordOnly` tiennent compte du nouveau critère.
- **FR-003** : **Contrôle** : dans la section « Autres filtres » du panneau, une sous-partie « Date » **au-dessus** de « Format », avec deux champs « Du » et « Au ». Chaque champ est vide par défaut ; il se remplit par un sélecteur de date (`DatePicker`, style champ, au clavier comme à la souris) et s'efface par un bouton. À l'activation, « Du » s'ouvre sur le **premier** jour daté de la vue, « Au » sur le **dernier** (décision Q1) ; sans aucune photo datée dans la vue, sur la date du jour. Pas de raccourci « jour de la photo sélectionnée » (décision Q2). Le résumé de la section montre la date et les formats posés.
- **FR-004** : le brouillon du panneau (`FilterDraft`) porte les deux bornes telles que saisies. « Appliquer » les convertit en `CaptureDayRange` (une borne : ce jour ; deux bornes inversées : échangées). « Fermer » abandonne, comme aujourd'hui.
- **FR-005** : chip `.captureDays` dans la rangée de chips, après « Format », avec sa croix. Titre : un jour (« 17 mars 2024 ») ou un intervalle (« 28 juil. – 9 août 2024 », forme courte de `AppLocale`).
- **FR-006** : nombre de photos sans date (FR US3) : calculé sur la vue avant le critère de date, affiché dans la section et dans l'aide de la chip, avec le nombre « pas encore lues » à part. Textes nouveaux dans `Localizable.xcstrings`, fr et en, pluriels compris.
- **FR-007** : **règle v3** : `CollectionRule.combinedWithDateVersion = 3`. Même forme que la v2, une à six règles, plus le champ `"file.captureDay"` : `{"field": "file.captureDay", "op": "between", "value": {"from": "AAAA-MM-JJ", "to": "AAAA-MM-JJ"}}`. Lecture **stricte** : clés exactes, deux jours valides (`CaptureDay(isoText:)`), `from <= to`, sinon non reconnue. Encodage : v3 seulement si un critère de date est posé ; sinon le chemin v2 ou v1 actuel, inchangé.
- **FR-008** : le nombre d'une collection v3 dans la barre latérale (`fetchSummaries`) et sa grille utilisent la même évaluation (`FilterContext`, qui reçoit les jours), pour ne jamais diverger (règle de la 024).
- **FR-009** : aucune écriture dans un fichier image, ni dans `src_*`, `dk_*`, `ai_*`. Seule `cull_collection` reçoit des règles v3, par le geste d'enregistrement existant.

### Architecture

- **FR-010** : `CullingCore` : `CaptureDayRange`, le critère dans `FilterCriteria` et `FilterContext`, la v3 dans `Collection.swift` (378 lignes aujourd'hui ; si l'ajout dépasse 500 lignes, l'encodage et la lecture des versions 2 et 3 passent dans un fichier `CollectionRuleCombined.swift`). Lecture `CatalogCollections.fetchFilterContext` complétée par les jours (`Catalog.captureDays`, slice 080).
- **FR-011** : `MediaHubCulling` : les jours de la bibliothèque sont tenus à jour par une **observation** du catalogue (`observeCaptureDays`, même modèle que `observeNoteSources`), hors du thread principal pour la lecture, livrée sur le thread principal. Pour ne rien coûter à qui n'utilise pas le filtre, l'observation n'est active que **pendant qu'un critère de date est posé** (filtre appliqué, brouillon du panneau ou portée d'une collection v3). Le nombre « pas encore lues » vient de la même lecture (`captureSummary`).
- **FR-012** : `LibraryProjection.Input` reçoit les jours ; la projection reste sans état et sans effet (slice 063).
- **FR-013** : **taille des fichiers** : `FilterBar.swift` fait déjà 1 247 lignes (au-delà de 800). La sous-partie « Date » du panneau, les textes de date et la conversion jour ↔ `Date` vont dans un **nouveau** fichier `FilterDateSection.swift`, appelé depuis `other(_:)`. `FilterBar.swift` ne reçoit que l'appel et le cas de chip. `AppModel` ne reçoit que l'abonnement et le passage des jours à la projection ; le chargement et le comptage vont dans un petit type dédié (`CaptureDayFilterSource`), sur le modèle des coordinateurs extraits en 076 et 077.

## Tests

### Caractérisation d'abord (sur le code actuel, avant toute modification de `Sources/`)

- **CT-1 Encodage v2 figé** : pour un jeu de critères sans date (chaque champ seul, puis tous ensemble), le JSON produit par `CollectionRule.encoding` est comparé **octet pour octet** à une valeur enregistrée dans le test. La v3 ne doit jamais le changer.
- **CT-2 Lecture stricte** : une règle v2 avec un champ inconnu (`"file.captureDay"`) est non reconnue aujourd'hui ; une règle de version 3 aussi. Fixe ce qu'une ancienne version de l'app fera d'une collection v3.
- **CT-3 Combinaison** : `LibraryProjection.base` avec une portée et deux critères rend l'intersection ; un couple dont un seul membre passe n'est pas une entrée.
- **CT-4 Nombre d'une collection = grille** : pour une collection v2, le nombre de `fetchSummaries` égale le nombre de photos de la grille de sa portée.
- **CT-5 Chips** : ordre et retrait individuel des chips existantes (décisions, étoiles, mot-clé, nom, formats).

### Tests de la slice

- **T-Range** : `CaptureDayRange` : une borne, deux bornes, bornes échangées, appartenance aux bornes incluses, années bissextiles.
- **T-Match** : `FilterCriteria.matches` avec et sans critère de date ; photo sans jour exclue ; la fonction du jour n'est pas appelée sans critère de date.
- **T-US1** à **T-US5** : modèle (`AppModel`) avec un catalogue de test où les jours sont posés par `writeKeywordRead`.
- **T-Rule** : v3 écrite seulement avec une date ; relue à l'identique ; toutes les formes mal formées non reconnues ; v1 et v2 inchangées (CT-1 reste vert).
- **T-Count** : nombre « sans date » et « pas encore lues » sur la vue avant le critère ; mise à jour quand une lecture range une date (observation).
- **T-Observation** : aucune observation des jours sans critère de date ; une observation pendant qu'il est posé ; arrêt quand il est retiré.
- **T-UI** : la sous-partie « Date » est au-dessus de « Format » ; deux champs vides par défaut ; marqueurs de mise en page ; textes en fr et en en.
- **T-L10n** : clés nouvelles présentes en fr et en en, pluriels compris ; aucun littéral français dans le code (scanner existant).
- **T-Non-régression** : tests existants des filtres (024), collections (004, 005, 011, 027, 079), période (007), recherche par contenu (046), inchangés et verts.

## Success Criteria *(mandatory)*

- **SC-001** : CT-1 à CT-5 écrits et verts sur le code actuel, avant le premier changement de `Sources/`.
- **SC-002** : mutations détectées : borne « au » exclue (T-US1.1) ; photo sans date incluse (T-US3) ; v3 écrite sans critère de date (CT-1) ; jour converti avec le fuseau de l'ordinateur dans le sélecteur (T-UI, fuseau forcé hors UTC dans le test) ; nombre « sans date » compté après le critère au lieu d'avant (T-Count).
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : sur Librairie (81 102 photos), appliquer et retirer un filtre de date ne fait pas sentir de ralentissement de la grille ; mesure du temps de recalcul de la projection avant et après, consignée dans `verification.md`.
- **SC-005** : validation manuelle par l'auteur, à distinguer des tests : intervalle à cheval sur deux mois, un seul jour, combinaison avec un autre filtre, nombre de photos sans date, collection intelligente v3 enregistrée puis rouverte après relance.

## Hors périmètre

- Repli sur le dossier `AAAA/MM` (décision du 2026-12-16 : pas de repli).
- Heure, fuseau, tri de la grille par date de prise de vue.
- Dates relatives (« 30 derniers jours ») : une collection ne change pas seule avec le temps.
- Affichage de la date dans le panneau d'info de la visionneuse : petite slice notée dans le suivi des chantiers.
- Modifier la date d'une photo.

## Décisions de l'auteur (2026-12-16)

- **Pas de repli** sur le dossier `AAAA/MM` pour les photos sans date EXIF.
- **Q1** : « Du » s'ouvre sur le premier jour daté de la vue, « Au » sur le dernier.
- **Q2** : pas de raccourci « jour de la photo sélectionnée » dans cette slice.
- **Q3** : bornes inversées échangées à l'application, sans message.
- Validés tels quels : place dans « Autres filtres » au-dessus de « Format », bornes incluses, un seul jour possible, nombre de photos sans date et « pas encore lues », règle v3 seulement avec une date, observation seulement pendant qu'un critère de date est posé, nouveau fichier `FilterDateSection.swift`.
