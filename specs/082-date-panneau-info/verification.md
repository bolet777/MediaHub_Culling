# Vérification : 082 Date de prise de vue dans le panneau d'info, depuis le catalogue

## Caractérisation (2026-12-17, code d'avant la slice)

CT-1 : les tests existants de la ligne d'info, verts sur le code d'avant la slice : `InspectorModelsTests` (10 tests), `AppLanguageInfrastructureTests`, `PreviewControllerTests` (6 tests), 0 échec. Le découpage « FORMAT · taille » puis la date, et « rien » avant la lecture, sont gardés.

**Assertions changées par la slice**, toutes voulues :

- `InspectorModelsTests.testInfoLineShowsTheCaptureDateOrASignalledFileDate` → `testInfoLineShowsTheStoredCaptureDayOrNoCaptureDate` : plus de « modifié le … » ; « sans date de prise de vue » à la place ; le jour vient d'un `CaptureDay` rangé, plus d'un instant EXIF.
- `InspectorHeaderTests.testPhotoAloneNamesThePhotoOnceWithACompactInfoLine` (test d'interface, vraie lecture de la fixture) : attendait « déc. 2026 » (« modifié le » + date du fichier de la fixture, sans EXIF). Il attend maintenant « · sans date de prise de vue » et jamais « déc. », avec une attente bornée (5 s) le temps que la lecture range la ligne. Ce test prouve aussi que `PhotoPreview` passe le catalogue.
- `InspectorModelsTests.testInfoLineAndAvailabilityNeverSayPresent` et `AppLanguageInfrastructureTests.testEndToEndEnglishDisplayFormsViaInjectedLanguage` : le format court du jour est vérifié par `FilterDateText.day` (081) au lieu de `PreviewInfoLine.date`, retiré.

## Implémentation

| Fichier | Changement | Lignes |
|---|---|---:|
| `Sources/CullingCore/CatalogCapture.swift` | `observeCaptureRead(forPhoto:onChange:)` : une ligne de `src_capture`, lecture hors du thread principal, livrée sur lui | 168 → 191 |
| `Sources/MediaHubCulling/PreviewController.swift` | `capture: CaptureRead?` suivi par abonnement, arrêté et relancé à chaque photo, garde de génération ; `show(…, catalog:)` ; plus de lecture du fichier | 115 → 113 |
| `Sources/MediaHubCulling/InspectorModels.swift` | `PreviewInfoLine.text(_:capture: CaptureRead?)` ; `CaptureDateState` et les deux `PreviewInfoLine.date` retirés | 169 → 144 |
| `Sources/MediaHubCulling/PhotoPreview.swift`, `AppModel.swift` | passage du catalogue à `show` (une ligne chacun) | — |
| `Localizable.xcstrings` | `PreviewInfoLine.noCaptureDate` ajoutée (« sans date de prise de vue » / « no capture date ») ; `PreviewInfoLine.modifiedOn` retirée | — |

Retiré du commit `3a1404f` : relecture du fichier (`readCapture`, `captureTask`, `CaptureMetadata.facts`), repli « modifié le », cas hors ligne, `CaptureDateState`, conversion d'instant par fuseau.

Décision d'implémentation : la ligne utilise `CaptureRead?` (type de la 080) au lieu d'un nouvel enum (FR-007 laissait le choix).

## Tests de la slice

`Tests/MediaHubCullingTests/DateInfoLineTests.swift`, 8 tests, verts :

| Test | Couvre |
|---|---|
| `testTLine_EachStateEndsTheLineAndNeverWithTheFileDate` | T-Line : daté, `undated`, `unreadable`, pas encore lue ; jamais la date du fichier |
| `testTSame_TheDayIsWrittenLikeTheFilterChip` | T-Same : même texte que la chip d'un jour |
| `testTL10n_EnglishLine` | T-L10n : « no capture date », « Mar 17, 2024 » |
| `testTZone_TheDayNeverSlipsWhateverTheComputerTimeZone` | T-Zone : quatre fuseaux forcés |
| `testTNoFile_TheShownPhotoTakesItsDateFromTheCatalogEvenWithoutTheFile` | T-NoFile, US1, US2 : fichiers de test sans EXIF, date venue du catalogue ; fichier retiré du disque, date toujours là |
| `testTOffline_TheDateShowsForAnOfflineLibrary` | T-Offline : bibliothèque `missing`, sans racine |
| `testTObserve_AnUnreadPhotoGetsItsDateWhenTheReadStoresIt` | US3 : rien, puis la date quand la lecture la range, sans changer de photo |
| `testTObserve_ChangingThePhotoStopsTheOldSubscription` | T-Observe : une livraison pour l'ancienne photo est ignorée ; la nouvelle suit sa ligne |

Les tests de modèle appellent `model.preview.show(…, catalog: model.catalog)`, le même appel que `PhotoPreview`.

## Mutations (SC-002)

Sources rétablies après chaque mutation, empreintes SHA identiques.

| Mutation | Tests rouges |
|---|---|
| M1 repli sur la date du fichier pour `undated` / `unreadable` | 4 (T-Line, T-L10n, T-NoFile, `InspectorModelsTests`) |
| M2 jour formaté avec le fuseau de l'ordinateur | 7, dont T-Zone |
| M3 date relue dans le fichier (comme `3a1404f`) | 4 (T-NoFile, T-Offline, les deux T-Observe) |
| M4 abonnement non relancé au changement de photo | 3 (T-NoFile, T-Offline, T-Observe changement) |

Note : une première tentative de M3 n'avait pas compilé (erreur masquée par les codes couleur du compilateur) ; elle a été refaite avec une mutation qui compile, résultat ci-dessus.

## Passe complète

Première passe : **2 507 réussis, 84 sautés, 1 échec**, `InspectorHeaderTests.testPhotoAloneNamesThePhotoOnceWithACompactInfoLine` : `JPG · 9 ko · sans date de prise de vue` au lieu de « … déc. 2026 ». Changement voulu par la slice (voir plus haut) ; assertion mise à jour, test vert 3 fois de suite seul.

Seconde passe : **2 508 réussis, 84 sautés, 0 échec**, `PROFILE full: OK`.

## Validation manuelle (SC-004)

Faite par l'auteur le 2026-12-17 : photo datée (même jour que la chip du filtre), photo sans date (« sans date de prise de vue »), bibliothèque hors ligne (date affichée) : **conforme sur les 3 points**.

## Non vérifié

- VoiceOver sur la ligne d'info (texte inchangé dans sa forme).
