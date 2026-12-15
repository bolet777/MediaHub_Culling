# Verification: Écriture de note allégée

## Mesure (SC-001, SC-003)

`CULLING_MEASURE_TESTS=1 swift test --filter NoteWriteMeasureTests` : build debug, JPEG fabriqué 6 000 × 4 000 (28,5 Mo), du clic à l'écriture vérifiée, 7 écritures, la première écartée.

| | Médiane | Min | Max | Sauvegardes restantes |
|---|---|---|---|---|
| Avant (code de `5a6ef5c`) | 3 349 ms | 3 275 ms | 3 357 ms | 7 |
| Après | 49 ms | 44 ms | 60 ms | 0 |

Baisse de la médiane : **98,5 %**. Une machine, un disque local, un build debug (l'application installée est en release) : les chiffres comparent, ils ne promettent pas une durée.

Profil de `RatingFileWrite.ecrire` seul : 3 172 → 55 ms ; `JPEGNoteCodec.preparer` 420 → 6 ms ; constat 2 758 → 25 ms ; analyse des segments 418 → 2 ms.

## Passe complète (SC-004)

`./Scripts/test.sh full`, 2026-12-15 : **2 513 tests, 2 431 réussis, 82 sautés, 0 échec** (394 s). Sautés : +1 par rapport à 072, `NoteWriteMeasureTests` (hors passe complète).

Après le message de la copie gardée (FR-009) : **2 515 tests, 2 433 réussis, 82 sautés, 0 échec**.

## Tests ajoutés ou changés

- `NotePreservationCheckTests` (nouveau) : écriture de note seule identique partout ; un octet de scan changé refuse (`contenuCompresse` et `pixels` modifiés) ; une table de quantification changée refuse (`metadonneesEtrangeres` et `pixels` modifiés) ; sortie illisible non vérifiée ; découpage des segments sans perte avec `FF 00` et marqueurs de reprise.
- `FileWriteIntegrationTests` : l'écriture vérifiée ne laisse aucune sauvegarde ni nom de sauvegarde ; un ancien journal de restauration reprend (deux coupures) puis efface la sauvegarde ; une coupure avant le remplacement garde la sauvegarde jusqu'à la reprise, qui l'efface.
- `HEICFileWriteProtectionTests` : les deux tests de restauration manuelle sont retirés (fonction retirée, FR-007) ; une écriture HEIC vérifiée ne garde pas de sauvegarde. La reprise d'une restauration HEIC journalisée est couverte par le test JPEG ci-dessus (même code, sans format).
- `FileWriteModelTests` : la file ne connaît plus `.restore` ; l'annulation d'une écriture en attente par `restoreSelectedFileRating` est retirée du test (fonction retirée ; l'interface ne la proposait plus depuis 071). Test renommé `testARefusedFormatAndAGroupDoNotWrite`.
- `NoteWriteMeasureTests` (nouveau, mesure).

Aucune assertion de préservation, de reprise ou de symétrie des formats n'est affaiblie. Les tests de T007 ont été écrits après le code (le code d'effacement existait déjà quand ils ont tourné) ; ils ont été vérifiés verts, pas d'abord rouges.

## Sabotage (revue de l'auteur, T013)

Copie jetable du dépôt (`rsync` sans `.build`), empreintes SHA-256 des 1 606 fichiers suivis du dossier de travail relevées avant et après. Mutation dans `FileWriteCoordination.conclure` : `if reglee { … removeItem … }` → `if reglee, decided.kind != .verified { … }` (plus d'effacement après une écriture vérifiée ; l'effacement quand l'original est remis reste).

Suites lancées : `FileWriteIntegrationTests`, `HEICFileWriteProtectionTests`, `NotePreservationCheckTests`, `NoteWriteFormatSymmetryTests`, `NoteFileTransactionTests`, `FileWriteModelTests`, `NotesWriteActivationTests`. **3 tests échouent** (4 assertions) :

- `FileWriteIntegrationTests.testAVerifiedWriteKeepsTheSamePhotoDecisionsAndCollectionsAndLeavesNoBackup` : une sauvegarde reste ;
- `FileWriteIntegrationTests.testAnOldRestoreJournalResumesOnTheSamePhoto` (deux assertions) : la sauvegarde de l'écriture qui précède le journal reste ;
- `HEICFileWriteProtectionTests.testAVerifiedHEICWriteLeavesNoBackup` : une sauvegarde reste.

Ne la voient pas : les tests du modèle (`FileWriteModelTests`, `NotesWriteActivationTests`), qui ne regardent pas le dossier de sauvegardes, et `testAnInterruptedWriteKeepsItsBackupUntilTheResume` (chemin de reprise, non muté). Dossier de travail inchangé après coup (seuls les fichiers du point T014, modifiés exprès, diffèrent) ; copie supprimée.

## Copie gardée nommée dans le message (T014, FR-009)

`FileWriteCoordination.ecrireUnePhoto` rend `EtatEcriture.sauvegardeGardee` quand la ligne d'échec nomme encore une sauvegarde (original non remis) ; `DirectFileOutcome.completed` la transmet ; `FileWriteCopy.blocked` ajoute « L'original n'a pas été remis ; sa copie est gardée ici : <chemin>. » (en : « The original was not put back; its copy is kept here: <path>. »). Un original remis ne nomme aucune copie.

Tests : `FileWriteIntegrationTests.testAnOriginalThatCannotBePutBackKeepsItsCopyAndNamesIt` (remplacement externe juste après l'écriture : fichier étranger gardé, copie gardée égale à l'original, nommée) ; `testAnOriginalPutBackNamesNoCopy` ; `DecisionPresentationTests` (texte). Limite : dans une écriture de groupe, le bilan de groupe ne nomme pas la copie.

## Écarts

- `RatingFileWrite.restaurer` est gardé : la reprise d'une écriture dont le constat refuse s'en sert.
- La reprise d'un journal `restore` antérieur à 073 est gardée.
- Les sauvegardes antérieures à 073 ne sont pas effacées : dossier de l'auteur, 125 fichiers, 911 Mo. À décider par l'auteur.
- Mots-clés et personnes encore lus dans les `.xmp` : décision de l'auteur du 2026-12-15 « pas de XMP » ; slice suivante (074).

## Contrôle manuel (T011)

Réussi le 2026-12-15 : l'auteur a fait les 5 étapes de [quickstart.md](quickstart.md) sur des copies.
