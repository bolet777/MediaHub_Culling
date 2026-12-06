# Diagnostic — deux méthodes, dix assertions

Reproduit le 2026-12-06, Swift 6.4.2, `swift test` en débogage, fichiers temporaires. Les deux méthodes échouent de façon identique sur `a5b313444a0a9dd8ccd701dd277f7ffedf53c276` et sur l’arbre d’avant cette correction. Détail des messages : [echecs-preexistants.md](../031-bound-thumbnail-cache/echecs-preexistants.md).

## `testWriteAndRestoreKeepTheSamePhotoDecisionsAndCollections`

Fichier : JPEG synthétique `photo.jpg` de `KeywordFixtures.jpeg(shade: 0.42)`, sans note XMP, dans un dossier temporaire. Catalogue `TestCatalog`. Chemin : `FileWriteCoordination.ecrireUnePhoto` puis `restaurerUnePhoto`, chacun suivi de `LibraryDiscovery`.

| Moment | Fichier | Note du catalogue | Décision, collection, identifiant |
|---|---|---|---|
| Avant écriture | JPEG sans `xmp:Rating` | 4, posée par `setRating` | conservées |
| Après écriture vérifiée et redécouverte | JPEG avec la note 4, taille changée | 4 | identiques. Une seule assertion échoue dans tout le test, donc ce passage tient. |
| Après restauration | octets d’origine, sans note | `nil` | identiques. L’assertion de la ligne 188 échoue ici. |

`LibraryDiscovery` ne relit pas la note. Le retrait a lieu dans `recordFileWrite` appelé par `adopterRestauration` : le jeton `noteDesOctets` du fichier remis est `absent`, l’accord précédent est `stars:4`, et `RatingSyncRules` adopte le fichier (`localUpdate: .drop`). Ce n’est pas un refus d’écriture, ni une fixture illisible, ni un décalage d’identité. C’est le rapprochement qui traite la restauration comme un changement extérieur.

La tranche 021 et le commentaire de `recordFileWrite` disent que la note locale n’est pas touchée par la restauration. Le code contredit ce contrat. La correction porte sur le code, pas sur l’attente « 4 ».

## `testZeroEtRejetSontRemplacesSansEcrireUnRejet`

Deux JPEG temporaires dans `Banc`.

| Étape | Fichier | Avant | Après l’appel | Lecture |
|---|---|---|---|---|
| Ligne 242 | `zero.jpg`, seul `<xmp:Rating>0</xmp:Rating>` | jeton `zero` | écriture vérifiée, `xmp:Rating` 2, 1 478 octets, ExifTool 13.36 | conforme. Cette étape ne fait pas partie des neuf assertions. |
| Ligne 248 | `rejet.jpg`, `<xmp:Rating>-1</xmp:Rating>` et `<MicrosoftPhoto:Rating>-1</MicrosoftPhoto:Rating>` | jeton `contradictory` | aucun remplacement, `failureReason` `structure`, constats `nonVerifie`, pas de sauvegarde | `agrees` renvoie faux pour tout champ Microsoft quand `xmp:Rating` vaut −1. `preparer` lève avant `relecture`. |

Le message joint `LectureExif.partagee.dernier`, rempli par l’étape `zero.jpg`, parce que l’échec n’appelle pas ExifTool. Le diagnostic ne décrit pas `rejet.jpg`.

La constitution 2.9.0 dit qu’un champ Microsoft présent en même temps qu’un rejet XMP est une divergence. Le refus de cette fixture est conforme. L’attente qui voulait l’effacer est obsolète. Un rejet XMP seul reste effaçable : `preparer` laisse passer `.rejected`, et « Sans note » retire le champ sans écrire −1 ni 0. `digiKam:PickLabel` n’entre pas dans ce jeton.
