# Feature Specification: Date approximative d'après le dossier AAAA/MM

**Feature Branch**: `083-repli-dossier` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-17

**Status**: Spec validée par l'auteur le 2026-12-17 (Q1 à Q4 : propositions retenues, Q4 précisée). Implémentée le 2026-12-17 ; validée manuellement par l'auteur le 2026-12-17 (SC-004). [Vérification](verification.md).

**Input**: demande de l'auteur du 2026-12-17, qui revient sur la décision « pas de repli » de la [081](../081-filtre-date/spec.md). Une photo sans date EXIF rangée dans un dossier `AAAA/MM` reçoit une date approximative : ce mois-là. La source reste distincte de l'EXIF (principe IV) et est affichée « d'après le dossier ». Pas de repli pour `1970/`.

## Mesure (catalogue réel, lecture seule, 2026-12-17)

| Bibliothèque | Photos sans date EXIF | Dans `1970/` (pas de repli) | Dans un autre `AAAA/MM` valide | Hors structure |
|---|---|---|---|---|
| Librairie | 3 041 | 941 | **2 100** | 0 |
| Librairie_Amateur | 33 | 0 | **33** | 0 |
| **Total** | **3 074** | 941 | **2 133** | 0 |

Toutes les photos sans date sont `undated` (aucune `unreadable`). Le dossier est fiable : parmi les photos **datées** rangées dans un `AAAA/MM` (hors `1970/`), le mois de l'EXIF est celui du dossier pour 77 786 sur 77 829 dans Librairie (99,94 %) et 12 341 sur 12 341 dans Librairie_Amateur. `1970/01/` contient aussi 232 photos datées par l'EXIF : elles gardent leur date EXIF.

## Principe

- **Quand** : une photo lue pour sa date (`src_capture` = `undated` ou `unreadable`) **et** rangée dans un dossier `AAAA/MM` reçoit le mois `AAAA-MM`, source « dossier ». Une photo datée par l'EXIF garde **toujours** la date EXIF : le dossier ne la corrige jamais. Une photo pas encore lue n'a encore aucune date (on ne sait pas encore si l'EXIF en a une).
- **Dossier** : la règle de forme de la [007](../007-year-month-navigation/spec.md) (`PeriodRules.placement`, cas `.month`) : premier dossier = année sur quatre chiffres, deuxième = mois `01` à `12`, à partir de la racine de la bibliothèque. Une seule règle de forme dans l'app.
- **`1970`** : année exclue du repli (horloge d'appareil remise à zéro). Ces photos restent « sans date ».
- **Précision** : un mois, jamais un jour. Le type est distinct de `CaptureDay` (`FolderMonth`, année + mois) : les deux ne se mélangent jamais dans un même champ.
- **Filtre** : une photo datée par son dossier entre dans un filtre de date **seulement si son mois entier est dans l'intervalle** (proposition de l'auteur, Q2). Aucun faux positif.
- **Panneau d'info** : « JPEG · 10,8 Mo · mars 2015, d'après le dossier » (Q3).

Ce qui ne change pas : `src_capture` et ses valeurs (aucune date de dossier n'y est écrite) ; la date EXIF partout où elle existe ; l'arbre des périodes (007) ; aucune écriture de fichier.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Filtre sur un intervalle qui couvre le mois (Priority: P1)

**Acceptance Scenarios**:

1. **Given** une photo sans date EXIF dans `2015/03/`, **When** le filtre est « du 01/03/2015 au 31/03/2015 » (ou plus large), **Then** elle est dans le résultat.
2. **Given** la même photo, **When** le filtre est « du 10/03/2015 au 20/03/2015 », ou un seul jour de mars, **Then** elle n'y est pas (mois pas entièrement couvert).
3. **Given** « du 15/02/2015 au 31/03/2015 », **Then** elle y est (mars entier couvert) ; une photo de `2015/02/` sans date n'y est pas.
4. **Given** une photo **datée** par l'EXIF du 12/07/2019 rangée dans `2015/03/`, **Then** seule sa date EXIF compte.
5. **Given** une photo sans date dans `1970/01/`, **Then** elle reste exclue et comptée « sans date ».
6. **Given** fin de mois et février bissextile (`2024/02/` couvert par « du 01/02 au 29/02/2024 »), **Then** inclus.

### User Story 2 - Nombres affichés par le filtre (Priority: P1)

**Acceptance Scenarios**:

1. **Given** un critère de date posé, **Then** le message de la 081 compte à part : les photos **sans aucune date** (« N photos sans date de prise de vue, exclues ») et les photos datées d'après le dossier **dont le mois est coupé** par l'intervalle (« M photos datées d'après le dossier, mois incomplet, exclues ») (Q4). Chaque partie n'apparaît que si son nombre n'est pas nul.
2. **Given** aucune des deux, **Then** aucun message.

### User Story 3 - Panneau d'info (Priority: P1)

**Acceptance Scenarios**:

1. **Given** une photo sans date EXIF dans `2015/03/`, **Then** la ligne d'info finit par « · mars 2015, d'après le dossier » (en : « · March 2015, from the folder »).
2. **Given** une photo sans date dans `1970/01/` ou hors structure, **Then** « · sans date de prise de vue » (082).

### User Story 4 - Collections intelligentes (Priority: P1)

**Acceptance Scenarios**:

1. **Given** une collection v3, **Then** son nombre et sa grille appliquent la même règle (mois entier couvert), par la même évaluation (`FilterContext`).
2. La règle v3 **ne change pas** de forme : aucune version 4. Une collection v3 enregistrée avant la 083 inclura, après elle, les photos datées par leur dossier dont le mois est couvert (changement d'évaluation, pas de règle). Seules des collections créées depuis le 2026-12-16 sont concernées. Accepté par l'auteur (2026-12-17) ; à noter dans `verification.md`.

### Edge Cases

- **Photo déplacée** (relocalisation) : son mois de dossier suit son nouveau chemin.
- **Relecture** : une photo qui gagne une date EXIF perd son mois de dossier ; l'inverse aussi.
- **Ouverture des sélecteurs « Du » / « Au »** (081, Q1) : premier et dernier jour **EXIF** de la vue seulement ; les mois de dossier ne les déplacent pas.
- **Couple DNG + JPEG** : chaque membre a sa propre date, comme dans la 081.

## Requirements *(mandatory)*

- **FR-001** : `CullingCore` : `FolderMonth` (année, mois ; `firstDay`, `lastDay` en `CaptureDay`) et `FolderMonth.of(relativePath:)` = `PeriodRules.placement` cas `.month`, année ≠ 1970.
- **FR-002** : `CaptureDayRange.covers(_ month: FolderMonth)` : `from <= month.firstDay && month.lastDay <= to`.
- **FR-003** : `FilterCriteria.matches` reçoit la date de la photo sous forme d'un enum (`.day(CaptureDay)`, `.folderMonth(FolderMonth)`, `nil`) au lieu d'un `CaptureDay?`. Jour : `contains` ; mois : `covers`.
- **FR-004** : `CaptureDaySnapshot` (081) porte, pour les photos lues sans jour, leur mois de dossier s'il existe. Calcul dans la lecture du catalogue (`fetchCaptureDaySnapshot`), à partir de `src_asset.rel_path`, hors du thread principal (Q1).
- **FR-005** : `CaptureDayStats` compte à part « sans date » et « mois incomplet » (US2) ; nouveaux textes fr et en, pluriels compris.
- **FR-006** : panneau d'info (082) : quatrième cas de la ligne, « mois année, d'après le dossier », mois en toutes lettres par `AppLocale` (`Date.FormatStyle`, calendrier grégorien UTC de la 081).
- **FR-007** : aucune écriture dans un fichier image ni dans `src_capture`, `dk_*`, `ai_*`, `cull_*`.

## Tests

- **CT** (code actuel) : une photo sans date dans `2015/03/` est exclue par tout filtre de date et comptée « sans date » ; le panneau (après 082) dit « sans date de prise de vue ». Ces tests changent de verdict avec la slice, c'est voulu ; ils sont listés dans la vérification.
- **T-Month** : `FolderMonth.of` sur `2015/03/a.jpg`, `2015/03/x/y/b.jpg` (mois), `2015/a.jpg`, `2015/13/b.jpg`, `Archive/2015/03/c.jpg`, `1970/01/d.jpg` (aucun).
- **T-Covers** : mois entier, coupé au début, coupé à la fin, un seul jour, février bissextile, bornes exactes.
- **T-US1** à **T-US4** : modèle avec catalogue de test.
- **T-Precedence** : EXIF présent dans un autre mois que le dossier : seul l'EXIF compte.
- **T-Count** : deux nombres séparés ; aucun message sans critère de date.
- **SC-002 mutations** : mois partiellement couvert accepté ; `1970` accepté ; dossier préféré à l'EXIF ; photo pas encore lue datée par son dossier.
- **Mesure** : refaire le tableau de la Mesure par le code (test de mesure sur une copie du catalogue, comme la 081) et le temps de lecture des jours (280 ms en 081) avec le calcul du mois.

## Success Criteria *(mandatory)*

- **SC-001** : 2 133 photos (2 100 + 33) reçoivent un mois de dossier ; 941 restent sans date ; mesure faite sur une copie.
- **SC-002** : mutations détectées.
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : validation manuelle : une photo de `2003/08/` sans EXIF (408 dans Librairie) avec « août 2003, d'après le dossier » dans le panneau ; filtre « du 01/08/2003 au 31/08/2003 » qui l'inclut, « du 10/08 au 20/08/2003 » qui l'exclut et la compte « mois incomplet » ; une photo de `1970/01/` toujours sans date.

## Hors périmètre

- Dossier d'année seule (`2015/a.jpg`) : pas de date à l'année.
- Date lue dans le **nom** du fichier (`IMG_20150312_…`).
- Écrire une date dans le fichier ou corriger une date EXIF.
- Tri de la grille par date.

## Décisions de l'auteur (2026-12-17)

- **Q1** : **calculé** à la lecture depuis le chemin relatif (règle de la 007) ; ni stockage ni migration. La source reste distincte par le type `FolderMonth`.
- **Q2** : une photo datée par son dossier n'entre dans le filtre que si son **mois entier** est dans l'intervalle.
- **Q3** : « mars 2015, d'après le dossier », en minuscules au milieu de la ligne.
- **Q4** : nombre « mois incomplet » compté à part du nombre « sans date » ; la ligne n'apparaît que si son nombre n'est pas nul.
- Effet sur les collections v3 existantes (évaluation changée, règle inchangée) : accepté, à noter dans `verification.md`.
- Pas de repli pour `1970/`.
