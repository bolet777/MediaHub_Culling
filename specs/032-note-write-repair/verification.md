# Vérification — 032

**Date** : 2026-12-06. **Statut** : **close le 2026-12-06, avec réserves**. Aucun essai dans la fenêtre. Commit local, aucun push, aucune installation dans `/Applications`. Les scripts de lancement et d’installation ne sont pas modifiés.

## Causes

La restauration enregistrait le jeton du fichier remis, souvent `absent`. Le rapprochement voyait un accord précédent à 4 étoiles et adoptait le fichier : la note locale disparaissait. La décision, la collection et l’identifiant restaient. La découverte ne relit pas la note ; le retrait avait déjà eu lieu dans `recordFileWrite`.

Le second échec portait sur un JPEG qui contenait à la fois `xmp:Rating` −1 et `MicrosoftPhoto:Rating` −1. La constitution traite ce couple comme une divergence. Le refus `structure`, avant tout remplacement, est conforme. Le message montrait `zero.jpg` parce que le relevé ExifTool partagé n’avait pas été recalculé pour `rejet.jpg`. Le remplacement d’un zéro par 2 étoiles passait déjà.

## Corrections

Une restauration (`kind == .local`) garde la note locale. Si le fichier remis ne porte pas la même note, la relation devient `needsWrite`. Une relecture du même jeton ne l’efface pas. Une relecture où seul un fichier extérieur a changé adopte toujours sa note.

L’essai efface un `xmp:Rating` −1 seul, sans écrire −1 ni 0. Il refuse, octets identiques, le couple rejet XMP et champ Microsoft. Le message d’échec interroge ExifTool sur l’URL de l’assertion. `digiKam:PickLabel` n’est pas lu ni écrit.

## Résultats

Les deux méthodes, deux fois de suite, 0 échec :

- `FileWriteIntegrationTests.testWriteAndRestoreKeepTheSamePhotoDecisionsAndCollections`
- `RatingWriteProbeTests.testZeroEtRejetSontRemplacesSansEcrireUnRejet`

Filtre d’écriture, de relecture et de restauration, HEIC compris : `FileWriteModelTests` 15, `FileWriteIntegrationTests` 3, `FileWriteProtectionTests` 8, `HEICFileWriteProtectionTests` 20, `RatingMetadataReadTests` 6, `RatingWriteProbeTests` 15, `FileWriteCatalogTests` 1, `RatingSyncCatalogTests` 6. Total 74, 0 échec.

`swift build` réussit. `swift test` une fois : `MediaHubCullingTests` 707 tests, 9 ignorés, 0 échec ; `CullingMediaTests` 566 tests, 46 ignorés, 0 échec ; `CullingCoreTests` 376 tests, 0 échec. Total **1 649 tests, 55 ignorés, 0 échec**.

## Limite

Pas d’essai dans la fenêtre. Pas de photothèque personnelle. Le défilement de la grille n’est pas repris ici.
