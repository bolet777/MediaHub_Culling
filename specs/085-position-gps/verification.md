# Vérification : 085 Position GPS en base, ligne de coordonnées et ouverture dans Plans

## Tests de caractérisation (2026-12-17, code actuel, aucun changement de `Sources/`)

Commande : `swift test --filter "CaptureMetadataTests|WritesKeepGPSPositionTests|WritesKeepCaptureDateTests|RereadWithoutSideEffectsTests|CaptureIndexingTests|CaptureCatalogTests|KeywordIndexingTests|KeywordBatchIndexingTests|PeopleIndexerTests|KeywordRefreshModelTests|InspectorModelsTests|PreviewControllerTests|InspectorHeaderTests|AppLanguageInfrastructureTests"`. Résultat : **125 tests, 0 échec**.

| CT | Test | Nouveau ou existant |
|---|---|---|
| CT-1 Lecture GPS par ImageIO | `CaptureMetadataTests.testCT1_GPSSurvivesImageIOWritingPerFormat`, `testCT1_NoGPSGivesNoDictionary`, `testCT1_ValuesAreUnsignedAndTheHemisphereIsInTheRef`, `testCT1_TheImageIOWriterFillsAndNormalizesRefsAndClampsTheLongitude`, `testCT1_ZeroZeroAndAVoidStatusAreReadAsWritten`, `testCT1_AnEmbeddedXMPPositionAloneYieldsAGPSDictionary`, `testCT1_EXIFGPSWinsOverADifferentEmbeddedXMP` | 7 nouveaux, dans le fichier existant |
| CT-2 Écritures et position | `WritesKeepGPSPositionTests.testCT2_ANoteWriteKeepsThePosition`, `testCT2_AKeywordWriteKeepsThePosition`, `testCT2_APickLabelWriteKeepsThePosition`, `testCT2_ARefusedHEICKeywordWriteLeavesTheFileUntouched` | 4 nouveaux (nouveau fichier, ajouté à l'exclusion du profil `fast` comme `WritesKeepCaptureDateTests`) |
| CT-3 Règle « une fois » | `CaptureIndexingTests.testTheBackfillReadsEveryPhotoOnceThroughTheNormalPathThenNothing`, `CaptureCatalogTests.testAPhotoWithoutADateReadNeedsReadingOnceAndOnlyOnce`, `PeopleIndexerTests.testAPhotoReadByThe003WithoutPeopleIsReadOnceMore`, `KeywordRefreshModelTests.testOpeningReadsOnlyChangesAndRefreshRereadsEveryPhoto` (⌘R relit tout, 084) | existants |
| CT-4 Relecture sans effet de bord | `RereadWithoutSideEffectsTests.testCT4_ARereadOfUnchangedFilesChangesNothingButReadInstants` | existant, **renforcé** : une photo datée et géolocalisée ajoutée aux fixtures ; sa ligne `src_capture` est vérifiée `dated 2024-03-17` avant la relecture. La comparaison parcourt toutes les tables `src_` et `cull_` : `src_location` y entrera seule après la migration v25 |
| CT-5 Annulation | `KeywordIndexingTests.testCancellationLeavesWholePhotosOnlyAndTheNextRunFinishes`, `KeywordBatchIndexingTests.testCancellation*` (3 tests), `CaptureIndexingTests.testACancelledBackfillResumesWithOnlyThePhotosStillWithoutADate` | existants |
| CT-6 Plans sans droit réseau | essai manuel, ci-dessous | — |
| CT-7 Inspecteur | `InspectorModelsTests` (dont `testInfoLineShowsTheStoredCaptureDayOrNoCaptureDate`), `InspectorHeaderTests.testPhotoAloneNamesThePhotoOnceWithACompactInfoLine`, `PreviewControllerTests`, `AppLanguageInfrastructureTests` | existants |

### Constats

1. **ImageIO garde le GPS qu'il écrit** en JPEG, PNG, TIFF, HEIC et GIF. Valeurs rendues en `NSNumber`, références en `String`. Précision : `48.858374` revient `48.858375` (JPEG, PNG, TIFF, HEIC) ou `48.8583733…` (GIF), écart sous 1e-5 degré. WebP : pas d'encodeur, non couvert.
2. **Valeurs sans signe** : l'hémisphère est dans la référence. ImageIO n'écrit pas une valeur négative : `-33.8688` revient `0`.
3. **L'écrivain ImageIO corrige** : il ajoute `N`/`E` à une position sans référence, met `n` en majuscule, remplace une référence inconnue (`X`) par `E`, ramène une longitude de 200 à 180. Une latitude de 123 est gardée. Conséquence : référence absente ou inconnue et longitude hors bornes ne se testent que sur le parseur (T-Parse). La spec est ajustée (US1.5).
4. **`0,0` et `GPSStatus = V` se lisent tels qu'écrits** : rien ne les écarte avant la règle de la 085.
5. **XMP intégré** : sans GPS dans l'EXIF, ImageIO fabrique le dictionnaire GPS à partir de `exif:GPSLatitude` / `exif:GPSLongitude` d'un XMP intégré (JPEG dont le segment XMP est inséré à la main, sans passer par ImageIO). Quand l'EXIF et le XMP diffèrent, l'EXIF gagne, quel que soit l'ordre des segments. La spec disait « XMP exclu » ; elle dit maintenant « ce qu'ImageIO rend : EXIF, sinon XMP intégré » (règle de la position, US1.8). Aucun `.xmp` voisin n'est concerné.
6. **Aucune écriture autorisée ne perd la position** : note (JPEG, PNG, TIFF, HEIC), mots-clés (mêmes formats), étiquette de choix (JPEG). Position relue identique, au bit près, après chaque écriture.
7. **HEIC sans date** : un HEIC écrit par ImageIO avec du GPS mais **sans date EXIF** ne porte aucun XMP ; l'écriture de mots-clés le **refuse** (`HEICNoteRefusal.xmpForm`, « pas de XMP d'image principale ») et laisse le fichier intact (octets et position identiques). Ce n'est pas une perte de position : c'est un refus existant, sans lien avec la 085. Les fixtures de CT-2 sont donc datées et géolocalisées, comme une photo d'appareil ; le cas sans date est fixé par un test à part.
8. **En passant** (date, hors 085) : un XMP écrit par `CGImageDestinationAddImageAndMetadata` avec `exif:DateTimeOriginal` ressort dans le dictionnaire EXIF pour un PNG, pas pour un JPEG, un TIFF ou un HEIC. Sans conséquence pour la 085 ; noté pour un éventuel retour sur la date.

### CT-6 : ouverture de Plans depuis l'app sandboxée, sans droit réseau (2026-12-17)

- Appel temporaire dans `CullingMain.main()`, déclenché par une variable d'environnement : `NSWorkspace.shared.open(maps://?ll=48.85837,2.29448&q=48.85837,2.29448)`.
- Bundle isolé (`./Scripts/run-app.sh --isolated`, `com.mediahub.MediaHubCulling.test`), droits vérifiés par `codesign` : `app-sandbox`, `files.bookmarks.app-scope`, `files.user-selected.read-write`. **Aucun droit réseau.**
- Résultat : `open` rend `true` ; Plans (fermé avant l'essai) se lance.
- **Libellé du repère : à confirmer à l'œil par l'auteur.** Ni capture d'écran ni Apple Events autorisés depuis la session de travail : je n'ai pas pu voir ce que Plans affiche.
- Fichier source remis à l'identique (`git checkout`, comparaison octet par octet avec la copie d'avant l'essai) ; bundle isolé reconstruit ensuite, sans l'appel (`strings` : 0 occurrence).

## Implémentation (2026-12-17)

| Fichier | Rôle | Lignes |
|---|---|---:|
| `Sources/CullingCore/GPSPosition.swift` (nouveau) | `GPSPosition`, `LocationRead`, `GPSPositionParser` (verdict détaillé pour la mesure) : types purs | 92 |
| `Sources/CullingCore/CatalogLocation.swift` (nouveau) | table `src_location`, écriture dans la transaction, « date ou position jamais lue », `locationRead`, `observeLocationRead`, `locationSummary` | 137 |
| `Sources/CullingCore/Catalog.swift` | migration `v25-src-location` | +4 |
| `Sources/CullingCore/CatalogKeywords.swift` | validation et écriture de la position dans `storeKeywordRead` ; condition de relecture ; `clearKeywordIndex` | 486 → 489 |
| `Sources/CullingCore/KeywordReading.swift` | `PhotoKeywordRead.location` | +4 |
| `Sources/CullingMedia/GPSMetadata.swift` (nouveau) | dictionnaire GPS des propriétés ImageIO → verdict ; `GPSStatus` pour la mesure | 24 |
| `Sources/CullingMedia/MetadataReader.swift` | date et position d'**un** appel `CGImageSourceCopyPropertiesAtIndex` (`propertyFacts`), GIF et WebP compris | 200 → 213 |
| `Sources/CullingMedia/KeywordIndexer.swift` | passe la position lue au catalogue | +1 |
| `Sources/MediaHubCulling/PreviewController.swift` | `location` suivie par abonnement (même garde de génération que la date) ; `openInMaps()` ; `openURL` injectable | 113 → 134 |
| `Sources/MediaHubCulling/InspectorModels.swift` | `PreviewLocationLine` : texte, libellé d'accessibilité, URL Plans | 149 → 193 |
| `Sources/MediaHubCulling/InspectorHeader.swift` | `PreviewLocationButton` : icône `mappin`, curseur main, aide « Ouvrir dans Plans » ; sous la ligne d'info | 358 → 407 |
| `Sources/MediaHubCulling/PhotoPreview.swift` | passage de la ligne et de l'action à l'en-tête | +2 |
| `Localizable.xcstrings` | 7 clés `PreviewLocation.*` (fr, en) | — |

`AppModel` n'est pas touché. Aucun droit ajouté au `.entitlements` (T-Entitlements). `FilterCriteria`, `CollectionRule` et les couples ne changent pas (SC-003).

**FR-006 vérifié dans le code** : aucune branche « remplissage ». La condition de relecture devient « date **ou** position jamais lue » (`fetchPhotoIDsWithoutCaptureOrLocation`) ; lecture et rangement sont ceux de toute relecture.

### Décisions d'implémentation

- **Valeur négative refusée** : le fichier porte des valeurs sans signe (constat CT-1). Une latitude ou une longitude négative dans le dictionnaire n'est pas interprétée (« hors bornes ») au lieu d'être signée deux fois. La spec ne le disait pas.
- **`0,0` refusé aussi par la base** (`CHECK`), en plus du parseur.
- **URL Plans construite par `URLComponents`** : le scanner de littéraux prend `//` dans une chaîne pour un début de commentaire.
- **Curseur main** : poussé au survol, rendu à la sortie **et** si la ligne disparaît sous la souris (changement de photo).

### Tests existants adaptés

- Listes de tables et nombre de migrations (25) : `RelaunchTests`, `CollectionCatalogTests`, `KeywordCatalogTests`, `ManualCollectionCatalogTests`, `PeriodIndexTests`, `RelocationCatalogTests`.
- Lectures fabriquées par les tests : elles portent maintenant une position lue (`location:`), comme une date depuis la 080. Sans elle, la photo reste « à lire » (FR-022) : `KeywordCatalogTests` (2 tests), `CaptureCatalogTests` (aide `read`), `PeopleCatalogTests` (aide `read`), `PerfFixtures.SyntheticReader`.
- Garde-fous de localisation : `N`, `S`, `E` et le format des coordonnées ajoutés à `shipped-translation-identity-allowlist.json` (identiques en fr et en, avec raison) ; `CatalogLocation.swift`, `GPSPosition.swift` et `GPSMetadata.swift` ajoutés à `localization-literal-ceiling.json` (plafond 0 ; message développeur de `CatalogLocation` dans l'exemption `catalog_invalid_read_developer`, comme `CatalogCapture`).
- `Scripts/test.sh` : `WritesKeepGPSPositionTests` et `LocationIndexingTests` exclus du profil `fast`, comme leurs équivalents de la 080. `LocationLineLayoutTests` est exclu des profils `fast` et `integration` par son nom (`LayoutTests`).

### Tests de la slice

| Test | Fichier | Nombre |
|---|---|---:|
| T-Parse | `CullingCoreTests/GPSPositionTests.swift` | 8 |
| T-Catalog, T-Migration, T-Effacement, observation | `CullingCoreTests/LocationCatalogTests.swift` | 10 |
| T-US1 à T-US4 (JPEG, PNG, TIFF, HEIC, GIF ; XMP intégré ; `0,0` ; `GPSStatus = V`) | `CullingMediaTests/LocationIndexingTests.swift` | 5 |
| T-Line, T-URL, T-Open, T-NoFile, T-Offline, T-Observe, T-L10n, T-Entitlements | `MediaHubCullingTests/LocationLineTests.swift` | 12 |
| T-Layout (vrai en-tête, clic synthétique) | `MediaHubCullingTests/LocationLineLayoutTests.swift` | 1 |
| Mesure SC-005 (sur demande seulement) | `CullingMediaTests/LocationRealLibraryMeasureTests.swift` | 1 |

Fixtures géolocalisées et insertion d'un XMP intégré : `Tests/Support/GPSFixtures.swift` (partagé avec CT-1).

Non couvert par un test automatisé : US1.7 (couple DNG + JPEG, une ligne par fichier) ne l'est que par construction (une ligne par photo, clé `asset_id`) ; aucune fixture DNG décodable n'existe.

### Mutations (SC-002)

Jouées une à une par un script : fichier muté, tests ciblés, fichier restauré ; empreintes SHA-256 des quatre fichiers vérifiées identiques à la fin.

| Mutation | Détectée par |
|---|---|
| M1 : ligne écrite seulement pour `located` | 8 tests, dont `testTheBackfillReadsEveryPhotoOnceThroughTheNormalPathThenNothing` et `testAPhotoWithoutAPositionReadNeedsReadingOnceAndOnlyOnce` |
| M2 : signe de la référence ignoré | `testTheReferenceGivesTheSign`, `testEveryFixtureGetsTheExpectedPosition` (4 tests) |
| M3 : `0,0` accepté | `testZeroZeroIsNoPositionButOneZeroIsAPosition`, `testEveryFixtureGetsTheExpectedPosition` (4 tests) |
| M4 : position jamais lue non relue (règle « une fois ») | `testTheV25MigrationAddsOnlyItsTableOnAnExistingCatalogue`, `testTheBackfillReads…` (4 tests) |
| M5 : URL formatée dans la langue de l'app | `testTURL_POSIXNumbersWhateverTheLanguage`, `testTOpen_…` |
| M6 : abonnement non relancé au changement de photo | `testTObserve_ChangingThePhotoStopsTheOldSubscription`, `testTNoFile_…`, `testTOpen_…` |

**Écart avec SC-002** : la mutation « position rangée hors de la transaction de `src_meta` » n'a pas été jouée. `writeLocation` ne reçoit qu'un `Database` déjà en transaction et n'est appelé que par `storeKeywordRead` : la sortir de la transaction demande de restructurer le code, pas une mutation d'une ligne. Remplacée par M4. La propriété reste vérifiée par T-US3 (« jamais de position sans sa lecture » après une annulation).

### Passe complète (SC-004, 2026-12-17)

`./Scripts/test.sh full` : **2 586 réussis, 86 sautés, 0 échec** (CullingCoreTests 555, CullingMediaTests 835, MediaHubCullingTests 1 282 en 5 lots).

## Mesure sur les bibliothèques réelles (SC-005, 2026-12-17)

Faite sur une **copie** du catalogue de l'application (sauvegarde SQLite en lecture seule, application ouverte), jamais sur le catalogue lui-même. La copie a reçu la migration v25 et le remplissage par le vrai `KeywordIndexer` ; les dossiers de photos ont seulement été lus (empreinte taille + date identique avant et après, vérifiée par le test). Outil : `LocationRealLibraryMeasureTests`, lancé avec `CULLING_085_MEASURE_CATALOG` et `CULLING_085_MEASURE_REPORT`. Une machine, un disque, build debug : les durées sont un ordre de grandeur.

### Lecture

- **Librairie : 39 390 photos avec position, 41 712 sans** (48,6 % géolocalisées). HEIC presque toutes (12 191 sur 12 533), JPG 27 144 sur 66 524 ; aucun PNG, TIFF, GIF ni WebP.
- **Librairie_Amateur : 453 avec position, 11 921 sans** (3,7 %) ; DNG 64 sur 2 875.
- **Aucune position rejetée par la règle** : toutes les photos sans position n'ont simplement pas de GPS. Aucun `0,0`, aucune référence manquante, aucune valeur hors bornes.
- **`GPSStatus` absent de toutes les photos** (ni `V` ni `A`) : la question Q-B ne se pose pas sur ces bibliothèques.
- Verdict relu identique à la ligne rangée pour toutes les photos. Aucune image illisible.
- **Dates et avertissements de lecture identiques avant et après** dans les deux bibliothèques : la relecture complète n'a rien changé d'autre.
- Durée du remplissage : 244 s pour Librairie, 35 s pour Librairie_Amateur (mesure ; la 080 avait vu l'app environ 7 fois plus lente que la mesure).
- Non mesuré : la part des positions venant d'un XMP intégré (sans GPS EXIF). ImageIO fusionne les deux dans les propriétés ; les distinguer demanderait de lire les segments du fichier.

Copie du catalogue : `/private/tmp/claude-501/s/508638948056/scratchpad/gps/measure`

### Librairie

- Racine : `/Volumes/Photos/Photos/Librairie`
- Photos à lire au départ : 81102 ; issue : `completed(read: 81102, failedPhotos: 0, notReread: 0)` ; durée : 244 s
- **Positions : 39390 avec position, 41712 sans position**, 0 illisibles, 0 non lues

Par format :

| Format | Avec position | Sans position | Illisibles | Non lues | Total |
|---|---|---|---|---|---|
| jpg | 27144 | 39380 | 0 | 0 | 66524 |
| heic | 12191 | 342 | 0 | 0 | 12533 |
| png | 0 | 1294 | 0 | 0 | 1294 |
| jpeg | 51 | 530 | 0 | 0 | 581 |
| dng | 4 | 119 | 0 | 0 | 123 |
| tif | 0 | 38 | 0 | 0 | 38 |
| gif | 0 | 7 | 0 | 0 | 7 |
| webp | 0 | 1 | 0 | 0 | 1 |
| tiff | 0 | 1 | 0 | 0 | 1 |

Seconde lecture des propriétés (motifs, `GPSStatus`), 75 s :

| Constat | Photos |
|---|---:|
| Sans position : pas de GPS (dictionnaire ou valeur absente) | 41712 |
| Sans position : `0,0` | 0 |
| Sans position : référence absente ou inconnue | 0 |
| Sans position : hors bornes ou valeur négative | 0 |
| Avec position : `GPSStatus = V` | 0 |
| Avec position : `GPSStatus = A` | 0 |
| Verdict relu différent de la ligne rangée | 0 |
| Fichier non relu (absent, illisible) | 0 |

| Dates (`src_capture`) | Avant | Après |
|---|---:|---:|
| dated | 78061 | 78061 |
| undated | 3041 | 3041 |
| unreadable | 0 | 0 |

| Avertissement | Avant | Après |
|---|---:|---:|
| Personnes non lues (`photosUnread`) | 8 | 8 |
| Lecture des personnes incomplète (`photosPotentiallyIncomplete`) | 6566 | 6566 |
| Mots-clés IPTC potentiellement non lus (`iptc_unread`) | 28386 | 28386 |
| Images illisibles (`image_status = unreadable`) | 0 | 0 |

### Librairie_Amateur

- Racine : `/Volumes/Photos/Photos/Librairie_Amateur`
- Photos à lire au départ : 12374 ; issue : `completed(read: 12374, failedPhotos: 0, notReread: 0)` ; durée : 35 s
- **Positions : 453 avec position, 11921 sans position**, 0 illisibles, 0 non lues

Par format :

| Format | Avec position | Sans position | Illisibles | Non lues | Total |
|---|---|---|---|---|---|
| jpg | 128 | 8963 | 0 | 0 | 9091 |
| dng | 64 | 2811 | 0 | 0 | 2875 |
| heic | 209 | 81 | 0 | 0 | 290 |
| jpeg | 52 | 63 | 0 | 0 | 115 |
| png | 0 | 3 | 0 | 0 | 3 |

Seconde lecture des propriétés (motifs, `GPSStatus`), 8 s :

| Constat | Photos |
|---|---:|
| Sans position : pas de GPS (dictionnaire ou valeur absente) | 11921 |
| Sans position : `0,0` | 0 |
| Sans position : référence absente ou inconnue | 0 |
| Sans position : hors bornes ou valeur négative | 0 |
| Avec position : `GPSStatus = V` | 0 |
| Avec position : `GPSStatus = A` | 0 |
| Verdict relu différent de la ligne rangée | 0 |
| Fichier non relu (absent, illisible) | 0 |

| Dates (`src_capture`) | Avant | Après |
|---|---:|---:|
| dated | 12341 | 12341 |
| undated | 33 | 33 |
| unreadable | 0 | 0 |

| Avertissement | Avant | Après |
|---|---:|---:|
| Personnes non lues (`photosUnread`) | 0 | 0 |
| Lecture des personnes incomplète (`photosPotentiallyIncomplete`) | 45 | 45 |
| Mots-clés IPTC potentiellement non lus (`iptc_unread`) | 2463 | 2463 |
| Images illisibles (`image_status = unreadable`) | 0 | 0 |

## Validation manuelle (SC-006)

Faite par l'auteur le 2026-12-17.
