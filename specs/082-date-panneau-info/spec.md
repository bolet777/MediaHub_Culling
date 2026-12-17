# Feature Specification: Date de prise de vue dans le panneau d'info, depuis le catalogue

**Feature Branch**: `082-date-panneau-info` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-17

**Status**: Spec validée par l'auteur le 2026-12-17 (Q1, Q2 : propositions retenues). Implémentée le 2026-12-17 ; validée manuellement par l'auteur le 2026-12-17 (SC-004). [Vérification](verification.md).

**Input**: demande de l'auteur du 2026-12-17. Le chantier « Date de prise de vue dans le panneau d'info » du suivi (reporté par la 081) est en partie fait par le commit `3a1404f` (« fix(inspector): show the capture date instead of the file date »), qui **relit le fichier** à chaque photo montrée et retombe sur la date du fichier. Depuis la [080](../080-date-prise-de-vue/spec.md), le jour de prise de vue est en base (`src_capture`) et sert au filtre de la [081](../081-filtre-date/spec.md). Le panneau doit dire **la même chose que le filtre**.

## Principe

La ligne d'info sous l'aperçu de l'inspecteur (`PreviewInfoLine`, « JPEG · 10,8 Mo · 17 mars 2024 ») prend sa date dans `src_capture`, jamais dans le fichier ni dans la date du fichier.

| Ligne `src_capture` de la photo montrée | Fin de la ligne d'info |
|---|---|
| `dated` | le jour, formaté comme dans la chip du filtre : « 17 mars 2024 » (fr), « Mar 17, 2024 » (en) |
| `undated` ou `unreadable` | « sans date de prise de vue », en minuscules (Q1) |
| aucune ligne (pas encore lue) | **rien** : « JPEG · 10,8 Mo » ; le jour apparaît seul quand la lecture le range (Q2) |

`undated` et `unreadable` disent la même chose parce que le filtre les traite de la même façon (exclues, comptées « sans date »). La photo pas encore lue n'a pas de texte à elle : c'est l'état que montre déjà la ligne pendant la lecture du fichier (`.pending` de `3a1404f`), et il ne dure que le temps du remplissage de la 080.

Ce qui ne change pas :

- `src_capture`, la passe de lecture, la migration v24 (080) ; le filtre de date (081) ;
- le reste de la ligne d'info (format, taille) et le reste de l'inspecteur ;
- aucune lecture ni écriture de fichier image pour cette ligne.

## Ce qui disparaît du commit `3a1404f`

- **La relecture du fichier** : `PreviewController.readCapture`, sa tâche `captureTask` et l'appel à `CaptureMetadata.facts(at:)` pour chaque photo montrée. Plus aucune ouverture du fichier pour la date.
- **Le repli sur la date du fichier** : le cas `.absent` qui écrit « modifié le 7 déc. 2026 » (`file.modifiedAt`), et la clé `PreviewInfoLine.modifiedOn` (« modifié le %@ » / « modified %@ ») retirée de `Localizable.xcstrings`.
- **Le cas « bibliothèque hors ligne »** : `3a1404f` ne lisait rien hors ligne et montrait la date du fichier. Le catalogue est lisible hors ligne : la date s'affiche aussi.
- **`CaptureDateState`** (`pending`, `instant`, `absent`) : remplacé par l'état lu dans `src_capture` (`CaptureRead?` de la 080).
- **`PreviewInfoLine.date(_ instant: CaptureInstant)`** et sa conversion par fuseau : un instant avec décalage (`+09:00`) était montré à l'heure de l'ordinateur et pouvait changer de jour. Le jour rangé est le jour civil écrit dans l'EXIF : il ne glisse jamais.
- **`PreviewInfoLine.date(_ date: Date)`** : ne sert plus qu'aux tests ; remplacé par le format du jour du filtre (`FilterDateText.day`), pour un seul format de jour dans l'app.

Deux écarts de `3a1404f` avec le filtre disparaissent avec lui :

1. **Champ lu** : `3a1404f` prend `DateTimeOriginal` s'il existe, même illisible, et ne regarde alors pas `DateTimeDigitized`. La 080 prend le premier des deux qui donne un jour valide. Une photo pouvait donc être « modifiée le … » dans le panneau et datée dans le filtre.
2. **Fuseau** : voir plus haut.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Photo datée (Priority: P1)

**Acceptance Scenarios**:

1. **Given** une photo dont `src_capture` dit `dated 2024-03-17`, **When** elle est montrée dans l'inspecteur, **Then** la ligne finit par « · 17 mars 2024 » (en : « · Mar 17, 2024 »), le texte même du jour dans la chip du filtre.
2. **Given** une photo dont l'EXIF porte `2024:03:17 23:41:00+09:00`, **Then** la ligne dit « 17 mars 2024 », quel que soit le fuseau de l'ordinateur (fuseau forcé hors UTC dans le test).
3. **Given** la bibliothèque est hors ligne, **Then** la date s'affiche (elle vient du catalogue).
4. **Given** une photo montrée, **Then** le fichier n'est pas ouvert pour la date (test : aucun appel au lecteur de date, sonde comme pour les écritures).

### User Story 2 - Photo sans date (Priority: P1)

**Acceptance Scenarios**:

1. **Given** `src_capture` dit `undated`, **Then** la ligne finit par « · sans date de prise de vue » (en : « · no capture date »).
2. **Given** `src_capture` dit `unreadable`, **Then** même texte.
3. **Given** l'une ou l'autre, **Then** la date du fichier n'apparaît jamais.
4. **Given** la même photo dans une vue avec un filtre de date, **Then** elle est comptée « sans date » par le filtre : panneau et filtre concordent.

### User Story 3 - Photo pas encore lue (Priority: P2)

**Acceptance Scenarios**:

1. **Given** la photo montrée n'a pas de ligne `src_capture`, **Then** la ligne d'info s'arrête à la taille (« JPEG · 10,8 Mo »).
2. **Given** la lecture range ensuite sa ligne, **Then** la date (ou « sans date de prise de vue ») apparaît sans changer de sélection.

### Edge Cases

- **Couple DNG + JPEG** : la date est celle du membre montré (`shown`), comme le format et la taille aujourd'hui.
- **Changement rapide de sélection** (flèches) : seule la photo montrée en dernier met à jour la ligne ; une réponse en retard pour une autre photo est ignorée.
- **Relecture d'un fichier modifié** : si son jour change dans `src_capture`, la ligne suit.
- **Langue** : le jour suit `AppLocale` ; le texte « sans date » passe par `L10n` (fr et en).

## Requirements *(mandatory)*

### Fonctionnel

- **FR-001** : la fin de la ligne d'info vient de `src_capture` selon le tableau du Principe. Plus aucune date de fichier dans cette ligne.
- **FR-002** : le jour est formaté par `FilterDateText.day` (081) : même texte que la chip.
- **FR-003** : nouvelle clé `PreviewInfoLine.noCaptureDate` : « sans date de prise de vue » / « no capture date ». Clé `PreviewInfoLine.modifiedOn` retirée.
- **FR-004** : aucune lecture de fichier image pour la ligne d'info ; aucune écriture nulle part.

### Architecture

- **FR-005** : `CullingCore` : `Catalog.observeCaptureRead(forPhoto:onChange:)`, observation d'**une** ligne de `src_capture` par sa clé (même modèle que `observeCaptureDays`, lecture hors du thread principal, livrée sur lui). `captureRead(forPhoto:)` existe déjà (080) et sert la lecture.
- **FR-006** : `MediaHubCulling` : `PreviewController` remplace `readCapture` par cet abonnement, arrêté et relancé à chaque photo montrée, avec la garde de génération existante. Le catalogue lui est passé par `show(…)`. `AppModel` ne reçoit rien de plus que ce passage.
- **FR-007** : `PreviewInfoLine.text(_:capture:)` reçoit `CaptureRead??` (ou un petit enum à trois cas : jour, sans date, pas encore lue) ; `CaptureDateState` disparaît.
- **FR-008** : tailles : `PreviewController.swift` (115 lignes), `InspectorModels.swift` (169), `CatalogCapture.swift` (168) restent loin de 500.

## Tests

### Caractérisation d'abord (sur le code actuel)

- **CT-1** : la ligne d'info d'une photo datée commence par « FORMAT · taille » et a trois segments ; pas de date : deux segments. Ce découpage reste.

### Tests de la slice

- **T-Line** : `PreviewInfoLine.text` pour `dated`, `undated`, `unreadable`, pas de ligne ; fr et en ; jamais la date du fichier (`modifiedAt` choisi dans un autre mois pour le prouver).
- **T-Same** : pour un jour donné, la fin de la ligne égale `FilterDateText.day` du même jour.
- **T-Zone** : fuseau de l'ordinateur forcé hors UTC (comme le test de la 081) : le jour ne glisse pas.
- **T-NoFile** : montrer une photo n'appelle aucune lecture de fichier pour la date.
- **T-Observe** : photo montrée sans ligne, puis `writeKeywordRead` range un jour : la ligne se met à jour ; changement de photo : l'ancien abonnement s'arrête, une réponse en retard est ignorée.
- **T-Offline** : bibliothèque hors ligne : la date s'affiche.
- **T-L10n** : clé nouvelle en fr et en ; `PreviewInfoLine.modifiedOn` absente ; aucun littéral français (scanner existant).
- Tests modifiés : `InspectorModelsTests.testInfoLineShowsTheCaptureDateOrASignalledFileDate` (réécrit : plus de « modifié le ») et `AppLanguageInfrastructureTests` (format de jour vérifié par `FilterDateText.day` au lieu de `PreviewInfoLine.date`).

## Success Criteria *(mandatory)*

- **SC-001** : CT-1 vert avant le premier changement de `Sources/`.
- **SC-002** : mutations détectées : repli sur la date du fichier remis (T-Line) ; jour formaté avec le fuseau de l'ordinateur (T-Zone) ; lecture du fichier remise (T-NoFile) ; abonnement non relancé au changement de photo (T-Observe).
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : validation manuelle par l'auteur : une photo datée (même jour que le filtre), une photo sans date (parmi les 3 041 de Librairie), bibliothèque hors ligne si possible.

## Hors périmètre

- Repli sur le dossier `AAAA/MM` : slice 083 (« Mars 2015, d'après le dossier » viendra s'ajouter au tableau du Principe).
- Heure de prise de vue, fuseau, appareil.
- Date dans la visionneuse plein écran ou la comparaison (aucune n'affiche de date aujourd'hui).

## Décisions de l'auteur (2026-12-17)

Numérotation : 082 (cette slice), puis 083 (repli sur le dossier), une slice à la fois.


- **Q1** : en minuscules au milieu de la ligne : « JPEG · 10,8 Mo · sans date de prise de vue ».
- **Q2** : photo pas encore lue : **rien** ; la date arrive seule par l'observation quand la lecture la range.
