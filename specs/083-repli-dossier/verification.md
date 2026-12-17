# Vérification : 083 Date approximative d'après le dossier AAAA/MM

## Caractérisation (2026-12-17, code d'avant la slice)

`Tests/MediaHubCullingTests/FolderDateCharacterizationTests.swift`, écrit et **vert sur le code d'avant la slice** (3 tests, 0 échec ; `Sources/` au commit `4e64e4a`). La slice change ces trois verdicts à dessein ; les assertions ont été mises à jour et les tests renommés :

| Test (avant → après) | Avant la 083 | Après |
|---|---|---|
| `…IsExcludedEvenWhenTheWholeMonthIsCovered` → `…IsKeptWhenTheWholeMonthIsCovered` | `2024/03/b.jpg` sans EXIF exclue de « 01/03 → 31/03/2024 » | retenue (mois couvert) |
| `testCT_ItIsCountedWithoutADate` → `testCT_ItIsNoLongerCountedWithoutADate` | comptée « sans date » : 2 + 5 | plus comptée : 1 + 5 ; « mois incomplet » 0 |
| `testCT_TheInfoLineSaysNoCaptureDate` → `testCT_TheInfoLineGivesTheFolderMonth` | « sans date de prise de vue » | « mars 2024, d'après le dossier » ; `vrac/e.jpg` reste « sans date » |

**Test d'une slice précédente modifié** : `DateInfoLineTests` (082) rangeait ses photos « sans date » dans `2024/03/`, qui reçoivent maintenant un mois de dossier. Elles passent dans `vrac/` (hors structure) pour que le test vérifie toujours « sans date de prise de vue ».

## Effet sur les collections v3 existantes (accepté par l'auteur le 2026-12-17)

La forme de la règle v3 ne change pas (aucune version 4). Son **évaluation** change : une collection v3 enregistrée avant la 083 inclut, après elle, les photos datées d'après leur dossier dont le mois est entièrement couvert par son intervalle. Seules des collections créées depuis le 2026-12-16 (slice 081) sont concernées. Le nombre de la barre latérale et la grille suivent la même évaluation (`FilterContext`, `testUS4_…`).

## Implémentation

| Fichier | Changement | Lignes |
|---|---|---:|
| `Sources/CullingCore/FolderMonth.swift` (nouveau) | `FolderMonth` (règle de forme de la 007, cas `.month` ; 1970 écartée ; années de `CaptureDay`, 1800 à 2200) ; `PhotoCaptureDate` (jour EXIF ou mois de dossier) ; `CaptureDayRange.covers`, `admits` | 58 |
| `Sources/CullingCore/CatalogCapture.swift` | `CaptureDaySnapshot.folderMonths` et `date(of:)` ; mois calculé à la lecture depuis `rel_path`, seulement pour les photos lues sans jour | 191 → 208 |
| `Sources/CullingCore/FilterCriteria.swift` | `matches(… captureDate:)` (`PhotoCaptureDate?`) ; `FilterContext.captureDays` devient l'instantané | 214 → 216 |
| `Sources/CullingCore/CatalogCollections.swift` | nombre d'une collection v3 : instantané complet | 1 ligne |
| `Sources/MediaHubCulling/LibraryProjection.swift` | filtre de la barre par `admits` ; nombres avec l'intervalle posé | 142 → 144 |
| `Sources/MediaHubCulling/CaptureDayFilterSource.swift` | `CaptureDayStats.folderPartial` ; un mois de dossier n'est plus « sans date » ; premier et dernier jour : EXIF seulement | 66 → 77 |
| `Sources/MediaHubCulling/FilterDateSection.swift` | `exclusion(… folderPartial:)` : seconde ligne seulement si non nulle ; `month(_:)` (« mars 2015 », UTC fixe) | 181 → 202 |
| `Sources/MediaHubCulling/InspectorModels.swift` | ligne d'info : « mars 2015, d'après le dossier » pour une photo lue sans date dans un mois de dossier | 144 → 149 |
| `Sources/MediaHubCulling/AppModel+CaptureDayFilter.swift` | passe `folderPartial` au texte | 38 → 40 |
| `Localizable.xcstrings` | `FilterDateText.folderPartial` (pluriel fr et en), `PreviewInfoLine.folderMonth` (« %@, d'après le dossier » / « %@, from the folder ») | — |

Aucune migration, rien de nouveau en base (décision Q1). Aucune écriture de fichier.

Décision d'implémentation : le texte d'exclusion met la ligne « mois incomplet » sous la ligne « sans date », séparées par un retour à la ligne (section du panneau et aide de la chip).

## Tests de la slice

| Fichier | Tests | Couvre |
|---|---:|---|
| `Tests/CullingCoreTests/FolderMonthTests.swift` | 5 | T-Month (formes reconnues ou non, 1970, `1080`, sous-dossiers), premiers et derniers jours (bissextiles, 1900), T-Covers (bornes exactes, coupé au début, à la fin, un jour), critère jour / mois, instantané du catalogue (EXIF prioritaire, 1970 avec et sans EXIF, illisible, pas encore lue) |
| `Tests/MediaHubCullingTests/FolderDateModelTests.swift` | 8 | US1 (mois entier, coupé, un jour, deux mois, EXIF prioritaire), US2 (deux nombres, ligne absente à zéro), US3 (ligne d'info, 1970, anglais, fuseau forcé), US4 (collection v3 : nombre = grille, photo qui gagne une date EXIF sort des deux) |
| `Tests/MediaHubCullingTests/FolderDateCharacterizationTests.swift` | 3 | CT, verdicts d'après la slice |
| `Tests/CullingCoreTests/FolderDateMeasureTests.swift` | 1 | mesure SC-001, sur demande seulement |

## Mutations (SC-002)

Sources rétablies après chaque mutation, empreintes SHA identiques. Détection des erreurs de compilation corrigée par rapport à la 082 (aucune mutation n'a échoué à compiler).

| Mutation | Tests rouges |
|---|---|
| M1 mois partiellement couvert accepté (chevauchement) | 3 |
| M2 1970 accepté | 3 |
| M3 dossier préféré à l'EXIF (mois calculé aussi pour les photos datées, lu en premier) | 11 |
| M4 photo pas encore lue datée par son dossier | 2 |
| M5 mois incomplet compté « sans date » | 1 |

## Mesure SC-001 (2026-12-17)

Copie fraîche du catalogue réel (`sqlite3 … ".backup"`, source ouverte en lecture seule) dans le dossier de travail de la session ; test `FolderDateMeasureTests` avec `CULLING_083_MEASURE_CATALOG` et `CULLING_083_MEASURE_REPORT`. Build debug, médiane de 9 lectures.

| Bibliothèque | Photos | Datées EXIF | Lues sans date | Mois de dossier | Sans date (dont `1970/`) | Pas encore lues | Lecture (ms) | Août 2003 entier / 10 au 20 août |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| Librairie | 81 102 | 78 061 | 3 041 | **2 100** | 941 (941) | 0 | 224,6 | 408 / 0 |
| Librairie_Amateur | 12 374 | 12 341 | 33 | **33** | 0 (0) | 0 | 34,3 | 0 / 0 |

Conforme à la mesure de la spec : 2 133 photos reçoivent un mois de dossier, les 941 de `1970/` restent sans date. La lecture des jours avec le calcul du mois reste du même ordre que celle de la 081 (280 ms, mesurée autrement).

## Passe complète

`./Scripts/test.sh full` : **2 524 réussis, 85 sautés, 0 échec**, `PROFILE full: OK`. Le saut de plus est la mesure SC-001, qui ne tourne que sur demande.

## Validation manuelle (SC-004)

Faite par l'auteur le 2026-12-17 : photo de `2003/08/` sans EXIF (« août 2003, d'après le dossier »), filtre du 01/08 au 31/08/2003 qui l'inclut, filtre du 10/08 au 20/08/2003 qui l'exclut et la compte « mois incomplet », photo de `1970/01/` toujours sans date : **conforme sur les 4 points**.

## Non vérifié

- Une collection v3 réelle enregistrée avant la slice, rouverte après : couvert par `testUS4_…` sur un catalogue de test.
- VoiceOver sur la seconde ligne du texte d'exclusion.
