# Échecs déjà présents sur `a5b3134`

Ces dix assertions ne font pas partie du cache de vignettes. Elles sont relevées ici pour ne pas les mélanger au bilan de la tranche 031. Les attentes des tests n’ont pas été modifiées.

**Commit de référence** : `a5b313444a0a9dd8ccd701dd277f7ffedf53c276`, checkout détaché isolé dans `/tmp/mh-031-ref-a5b3134`, retiré ensuite. **Arbre courant** : le même dépôt, avec les fichiers de la tranche 031 non commités. `HEAD` est ce commit.

**Outil** : Apple Swift 6.4.2 (`swiftlang-6.4.2.1.9`), `swift test` en débogage, sans variable ajoutée. Filtre identique des deux côtés :

`testWriteAndRestoreKeepTheSamePhotoDecisionsAndCollections|testZeroEtRejetSontRemplacesSansEcrireUnRejet`

Les deux fichiers de test ont le même condensé SHA-1 sur le commit et dans l’arbre courant :

- `Tests/CullingMediaTests/FileWriteIntegrationTests.swift` — `e3db211d8997c9f6e4c54e1f8535e66fe57ffbb2`
- `Tests/CullingMediaTests/RatingWriteProbeTests.swift` — `0cd741df4161f10b55a3f351a187a73b8787bd1d`

Deux exécutions sur le commit, puis deux sur l’arbre courant, le 2026-12-06. Les quatre sorties portent les mêmes dix assertions. Rien ne change avec l’ordre ni d’un passage à l’autre. ExifTool annoncé dans le diagnostic : 13.36.

## `FileWriteIntegrationTests.testWriteAndRestoreKeepTheSamePhotoDecisionsAndCollections`

Une assertion, ligne 188, dans `assertMemePhoto` :

`XCTAssertEqual failed: ("nil") is not equal to ("Optional(4)")`

`ratings(inLibrary:)[id]?.value` revient `nil` là où l’essai attend 4 étoiles. Le test ne signale qu’une assertion : la décision, la collection et l’identité de fichier comparées dans le même helper passent.

## `RatingWriteProbeTests.testZeroEtRejetSontRemplacesSansEcrireUnRejet`

Neuf assertions, toutes rapportées à la ligne 248, `assertVerifie` sur l’effacement d’une note `<xmp:Rating>-1</xmp:Rating>`. L’écriture de 2 étoiles à la place d’un zéro, ligne 242, ne fait pas partie des échecs.

`EtatEcriture.kind` vaut `failed`, `failureReason` vaut `structure`, les cinq constats de préservation valent `nonVerifie`, `preuve?.acceptee` vaut `false`, et `sauvegarde` est absente (`XCTUnwrap` attendait `SauvegardeEcriture`). Le message joint `LectureExif.partagee.dernier`, qui contient encore le relevé du fichier précédent, `zero.jpg` : JPEG 64×48, 1 478 octets, `XMP-xmp:Rating` 2, `XMPToolkit` « XMP Core 4.4.0-Exiv2 ». Ce relevé est celui de l’étape qui a réussi, pas une lecture de `rejet.jpg`.

Les chemins temporaires et les horodatages changent d’un essai à l’autre. Le type, la taille, la note XMP et la raison `structure` restent les mêmes sur le commit et sur l’arbre courant.

Ce relevé reste celui de la clôture de la 031. La correction est dans [032-note-write-repair](../032-note-write-repair/verification.md). Elle ne change pas les messages reproduits ci-dessus.
