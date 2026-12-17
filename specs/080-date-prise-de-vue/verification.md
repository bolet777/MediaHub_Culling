# Vérification : 080 Date de prise de vue en base

## Tests de caractérisation (2026-12-16, code actuel, aucun changement de `Sources/`)

Commande : `swift test --filter "KeywordIndexingTests|KeywordBatchIndexingTests|PeopleIndexerTests|CaptureMetadataTests|RereadWithoutSideEffectsTests|WritesKeepCaptureDateTests"`. Résultat : **50 tests, 0 échec**.

| CT | Test | Nouveau ou existant |
|---|---|---|
| CT-1 Lecture EXIF | `CaptureMetadataTests.testCT1_*` (7 tests) | nouveaux, dans le fichier existant |
| CT-2 Relecture d'une photo inchangée | `KeywordIndexingTests.testSecondRunReadsNothingAndAChangedFileReadsOnlyItsPhoto`, `testUnreadableFilesAreRetriedOnlyOnExplicitRefresh` | existants |
| CT-3 Règle « une fois » (006) | `PeopleIndexerTests.testAPhotoReadByThe003WithoutPeopleIsReadOnceMore` | existant |
| CT-4 Relecture sans effet de bord | `RereadWithoutSideEffectsTests.testCT4_ARereadOfUnchangedFilesChangesNothingButReadInstants` | nouveau |
| CT-5 Annulation et reprise | `KeywordIndexingTests.testCancellationLeavesWholePhotosOnlyAndTheNextRunFinishes`, `KeywordBatchIndexingTests.testCancellation*` (3 tests) | existants |
| CT-6 Écritures et date | `WritesKeepCaptureDateTests.testCT6_*` (3 tests) | nouveaux |

### Constats

1. **Le parseur actuel vérifie déjà le calendrier et l'heure.** `CaptureInstantParser` refuse `2023:02:30` et `2023:02:29`, et une heure invalide même si le jour est valide (`2024:03:17 25:00:00`). Il n'a pas de borne d'année (`0001:01:01` passe). La règle de la spec a été alignée : même validité que ce parseur, plus la borne 1800–2200 pour le jour seulement.
2. **ImageIO garde la date EXIF d'un GIF qu'il écrit.** J'avais supposé l'inverse. Un GIF peut donc être daté. WebP n'a pas d'encodeur ImageIO sur cette machine : aucun test synthétique possible, la mesure SC-005 dira ce que contiennent les vrais fichiers.
3. **`TIFF DateTime` seul n'est pas lu comme date de prise de vue**, ni l'absence d'EXIF : `instant == nil`.
4. **Relecture de fichiers inchangés** (CT-4, 30 photos, dont une note locale en attente et une décision) : toutes les tables `src_` et `cull_` sont identiques ligne à ligne, **sauf** les colonnes d'instant de lecture : `read_at` des tables `src_` et `cull_rating_sync.updated_at`. Cette dernière est réécrite à chaque lecture d'une note, même identique. Aucun code ne la relit (seul `ai_embedding` relit son propre `updated_at`). La note locale en attente reste en attente (règle 072). Le dossier de photos n'est pas écrit.
5. **Écriture de mots-clés** : un mot-clé hiérarchique exige une hiérarchie déjà présente dans le fichier (`hierarchyMissing`, règle de la 036). CT-6 utilise donc un mot-clé simple. Note et mots-clés laissent la date EXIF intacte en JPEG, PNG, TIFF et HEIC (ajouté le 2026-12-16 à la demande de l'auteur : l'écriture de note HEIC est prise en charge depuis la 023 ; la fixture est un HEIC simple de l'encodeur du système, sans carte de gain). L'étiquette de choix, JPEG seulement, aussi.

### Passe `./Scripts/test.sh integration` (2026-12-16)

Les deux nouvelles classes d'intégration (`RereadWithoutSideEffectsTests`, `WritesKeepCaptureDateTests`) sont ajoutées à la liste d'exclusion du profil `fast`, comme `PeopleIndexerTests` et `CompatibleNoteWriteTests`.

Résultat : **2 198 réussis, 56 sautés, 1 échec**. L'échec est `ContentSearchToCollectionTests.testWeakBannerBlocksOnlyWhileItHidesTheResults` (slice 079), sans lien avec cette slice : aucun fichier de `Sources/` ni de `MediaHubCullingTests` n'est modifié. Relancé seul trois fois, puis avec sa classe deux fois : vert à chaque fois. Instable sous la charge de la passe complète ; noté à part, non traité ici.

## Implémentation (2026-12-16)

| Fichier | Rôle | Lignes |
|---|---|---:|
| `Sources/CullingCore/CaptureDay.swift` (nouveau) | `CaptureDay`, `CaptureRead`, `CaptureDayParser` : types purs | 80 |
| `Sources/CullingCore/CatalogCapture.swift` (nouveau) | table `src_capture`, écriture dans la transaction, lectures `captureRead`, `captureDays`, `captureSummary` | 129 |
| `Sources/CullingCore/Catalog.swift` | migration `v24-src-capture` | +4 |
| `Sources/CullingCore/CatalogKeywords.swift` | validation et écriture de la date dans `storeKeywordRead` ; « date jamais lue » dans `photosNeedingKeywordRead` ; `clearKeywordIndex` | 476 → 482 |
| `Sources/CullingCore/KeywordReading.swift` | `PhotoKeywordRead.capture` | +4 |
| `Sources/CullingMedia/MetadataReader.swift` | date lue dans la même ouverture ; GIF et WebP : ouverture limitée aux propriétés | 180 → 200 |
| `Sources/CullingMedia/KeywordIndexer.swift` | passe la date lue au catalogue | +1 |

`MediaHubCulling` n'est pas touché (FR-013). Aucun texte d'interface. `CaptureMetadata`, les couples, `FilterCriteria` et `CollectionRule` ne changent pas (SC-003).

**FR-007a vérifié dans le code** : aucune branche « remplissage ». La seule différence est la condition `withoutCapture` dans `photosNeedingKeywordRead` ; la lecture (`readPhoto`) et le rangement (`storeKeywordRead`, garde `stale`, `storeFileRating` de la 072) sont ceux de toute relecture.

Un écart de règle, décidé à l'implémentation : si `DateTimeOriginal` est présent mais **inutilisable** (par exemple `0000:00:00`), `DateTimeDigitized` est essayé. La spec disait « à défaut » ; `CaptureMetadata` (couples) ne fait pas ce repli et reste inchangé.

### Tests existants adaptés

- Listes de tables et nombre de migrations (24) : `RelaunchTests`, `CollectionCatalogTests`, `KeywordCatalogTests`, `ManualCollectionCatalogTests`, `PeriodIndexTests`, `RelocationCatalogTests`.
- Lectures fabriquées par les tests : elles portent maintenant une date lue (`capture:`), comme elles portaient déjà `people:` depuis la 006. Sans elle, la photo reste « à lire », comme prévu par FR-012 : `KeywordCatalogTests` (2 tests), `PeopleCatalogTests` (aide `read`), `PerfFixtures.SyntheticReader`.
- `NoSidecarStorageMigrationTests` : après la migration complète, la photo ordinaire est aussi à relire, une fois, pour sa date (v24).

### Tests de la slice

| Test | Fichier | Nombre |
|---|---|---:|
| T-Parse | `CullingCoreTests/CaptureDayTests.swift` | 6 |
| T-Catalog, T-Migration, T-Effacement | `CullingCoreTests/CaptureCatalogTests.swift` | 9 |
| T-US1 à T-US4 | `CullingMediaTests/CaptureIndexingTests.swift` (ajouté à l'exclusion du profil `fast`) | 5 |
| Mesure SC-005 (sur demande seulement) | `CullingMediaTests/CaptureRealLibraryMeasureTests.swift` | 1 |

### Mutations (SC-002)

Jouées une à une, fichier sauvegardé puis restauré ; empreintes SHA-256 des quatre fichiers vérifiées identiques à la fin.

| Mutation | Détectée par |
|---|---|
| M1 : ligne écrite seulement pour une photo datée | 9 tests, dont `testTheBackfillReadsEveryPhotoOnceThroughTheNormalPathThenNothing` et `testAPhotoWithoutADateReadNeedsReadingOnceAndOnlyOnce` |
| M2 : `DateTimeDigitized` avant `DateTimeOriginal` | `testOriginalWinsThenDigitizedThenNothing`, `testEveryFixtureGetsTheExpectedDate` |
| M3 : date rangée par l'indexeur dans sa propre transaction, dès la lecture | `testACancelledBackfillResumesWithOnlyThePhotosStillWithoutADate`, et 6 tests du catalogue |
| M4 : jour converti en UTC quand la valeur porte un décalage | `testTheDayIsTheOneWrittenWithoutAnyTimeZone` |

## Mesure SC-005 (2026-12-16)

Faite sur une **copie** du catalogue de l'application (sauvegarde SQLite en lecture seule), jamais sur le catalogue lui-même. La copie a reçu la migration v24 et le remplissage par le vrai `KeywordIndexer` ; les dossiers de photos ont seulement été lus (empreinte taille + date identique avant et après, vérifiée par le test). Outil : `CaptureRealLibraryMeasureTests`, lancé avec `CULLING_080_MEASURE_CATALOG` et `CULLING_080_MEASURE_REPORT`. Une machine, un disque, build debug : les durées sont un ordre de grandeur.

### Lecture

- **Photos sans date** : 3 041 sur 81 102 dans Librairie (3,7 %), 33 sur 12 374 dans Librairie_Amateur (0,3 %). Toutes sont rangées dans un dossier `AAAA/MM` reconnu : un repli sur le dossier les daterait toutes, au mois près (à décider par l'auteur).
- Dans Librairie, les photos sans date sont surtout des JPEG (2 522) et des PNG (411 sur 1 294, soit 32 % des PNG).
- Les GIF (7) et le WebP (1) ne sont pas datés.
- `DateTimeDigitized` ne sert que pour 21 photos. Aucune image illisible.
- **Avertissements de lecture identiques avant et après** dans les deux bibliothèques : la relecture complète n'a rien changé d'autre (Q-C).
- Durée : 236 s pour Librairie, 37 s pour Librairie_Amateur.

### Librairie

- Racine : `/Volumes/Photos/Photos/Librairie`
- Photos à lire au départ : 81102 ; issue : `completed(read: 81102, failedPhotos: 0, notReread: 0)` ; durée : 236 s
- Dates : 78061 datées, 3041 sans date, 0 illisibles, 0 non lues

Par format :

| Format | Datées | Sans date | Illisibles | Non lues | Total |
|---|---|---|---|---|---|
| jpg | 64002 | 2522 | 0 | 0 | 66524 |
| heic | 12479 | 54 | 0 | 0 | 12533 |
| png | 883 | 411 | 0 | 0 | 1294 |
| jpeg | 540 | 41 | 0 | 0 | 581 |
| dng | 123 | 0 | 0 | 0 | 123 |
| tif | 33 | 5 | 0 | 0 | 38 |
| gif | 0 | 7 | 0 | 0 | 7 |
| webp | 0 | 1 | 0 | 0 | 1 |
| tiff | 1 | 0 | 0 | 0 | 1 |

Photos sans date selon leur dossier (`FolderPeriod`) :

| Dossier AAAA/MM | Dossier AAAA seul | Hors structure |
|---|---|---|
| 3041 | 0 | 0 |

Champ EXIF des photos datées :

| Champ | Photos |
|---|---|
| digitized | 21 |
| original | 78040 |


| Avertissement | Avant | Après |
|---|---:|---:|
| Personnes non lues (`photosUnread`) | 8 | 8 |
| Lecture des personnes incomplète (`photosPotentiallyIncomplete`) | 6566 | 6566 |
| Mots-clés IPTC potentiellement non lus (`iptc_unread`) | 28386 | 28386 |
| Images illisibles (`image_status = unreadable`) | 0 | 0 |

### Librairie_Amateur

- Racine : `/Volumes/Photos/Photos/Librairie_Amateur`
- Photos à lire au départ : 12374 ; issue : `completed(read: 12374, failedPhotos: 0, notReread: 0)` ; durée : 37 s
- Dates : 12341 datées, 33 sans date, 0 illisibles, 0 non lues

Par format :

| Format | Datées | Sans date | Illisibles | Non lues | Total |
|---|---|---|---|---|---|
| jpg | 9059 | 32 | 0 | 0 | 9091 |
| dng | 2875 | 0 | 0 | 0 | 2875 |
| heic | 290 | 0 | 0 | 0 | 290 |
| jpeg | 115 | 0 | 0 | 0 | 115 |
| png | 2 | 1 | 0 | 0 | 3 |

Photos sans date selon leur dossier (`FolderPeriod`) :

| Dossier AAAA/MM | Dossier AAAA seul | Hors structure |
|---|---|---|
| 33 | 0 | 0 |

Champ EXIF des photos datées :

| Champ | Photos |
|---|---|
| original | 12341 |


| Avertissement | Avant | Après |
|---|---:|---:|
| Personnes non lues (`photosUnread`) | 0 | 0 |
| Lecture des personnes incomplète (`photosPotentiallyIncomplete`) | 45 | 45 |
| Mots-clés IPTC potentiellement non lus (`iptc_unread`) | 2463 | 2463 |
| Images illisibles (`image_status = unreadable`) | 0 | 0 |


## Passe complète (2026-12-16)

`./Scripts/test.sh full` : **2 471 réussis, 83 sautés, 0 échec**, `PROFILE full: OK` (96 s). Le test de mesure est sauté sans ses variables d'environnement.

Premier essai, avant correction : 2 469 réussis, 2 échecs, causés par cette slice. Le scanner de chaînes signalait le message d'erreur développeur de `CatalogCapture.swift`. Corrigé en ajoutant le fichier à l'exception documentée `catalog_invalid_read_developer` (avec `CatalogKeywords.swift` et `CatalogPeople.swift`), et un plafond de 0 pour `CatalogCapture.swift` et `CaptureDay.swift`.

## Validation manuelle (2026-12-16, par l'auteur, à distinguer des tests)

App de développement (`./Scripts/run-app.sh`, build debug), **vrai catalogue**. Constats lus dans le catalogue en lecture seule pendant l'essai.

- Migration v24 appliquée au lancement (`v24-src-capture`).
- Librairie_Amateur : remplissage complet, 12 341 datées, 33 sans date : identique à la mesure.
- Librairie : la première passe s'est arrêtée à 22 250 photos lors d'un changement de bibliothèque. Après réouverture, la découverte (« Exploration de la bibliothèque… ») a duré environ une minute, puis la lecture a **repris à 22 250** et ne relu que le reste. Fin à 22 h 03, environ 16 minutes après la reprise : 78 061 datées, 3 041 sans date, 0 illisible : identique à la mesure.
- Progression « Lecture … n / total » visible dans la ligne d'état (confirmé par l'auteur).
- **Tri resté fluide pendant la passe** (confirmé par l'auteur).
- Avertissements de lecture inchangés dans le vrai catalogue : Librairie 8 / 6 566 / 28 386, Librairie_Amateur 0 / 45 / 2 463 (personnes non lues / lecture des personnes incomplète / IPTC potentiellement non lu).

### Constats, non traités ici

1. **Durée réelle** : environ 60 photos par seconde dans l'app, contre 440 dans la mesure. Cause non recherchée (build debug, autres tâches de fond possibles après la découverte). À mesurer avant toute optimisation.
2. **Découverte sans chiffre** : pendant environ une minute, seule la mention « Exploration de la bibliothèque… » s'affiche, ce qui a fait croire à un blocage. Comportement antérieur à cette slice.
