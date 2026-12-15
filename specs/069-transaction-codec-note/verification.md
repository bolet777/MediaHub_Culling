# Vérification — slice 069

## T001 — Ligne de base (2026-12-15)

Filtre de `quickstart.md` sur `1d72203`+068 : **152 tests, 9 sautés, 0 échec** (CullingMedia 108 dont 9 sautés, MediaHubCulling 44).

Inventaire public de `RatingFileWrite.swift` : 48 lignes, conservé hors dépôt pour comparaison.

## T002-T003 — Caractérisation sur l'ancien code

- `NoteWriteFormatSymmetryTests` (nouveau) : 11 tests, chaque sortie de la transaction × JPEG/PNG/TIFF (succès, empreinte périmée, dossier de sauvegarde voisin, journal en échec, changement pendant préparation, interruption avant/après remplacement, remplacement externe, changement pendant relecture, fichier disparu, restauration). **11/11 verts sur l'ancien code.**
- `NotesWriteActivationTests.testAnExternalChangeWhileTheWriteIsHeldBeforeReplaceIsRefused` (contrôle C de 062) : **vert sur l'ancien code**. Le contrôle B l'était déjà (`testDisablingNotesStopsTheWriteHeldBeforeReplace`).

## T004-T010 — Découpage

| Fichier | Lignes | Contenu |
|---|---:|---|
| `RatingFileWrite.swift` | 164 (1 219 avant) | façade, détection de format, préparation par format, empreinte |
| `RatingFileWriteTypes.swift` | 148 | types publics, `bilan` |
| `NoteFileTransaction.swift` | 172 | sauvegarde, journal, injections, relectures, remplacement, restauration |
| `JPEGNoteCodec.swift` | 242 | segments, Exif, MPF, paquet éditable, reconstruction, `JPEGStandardPacket` |
| `XMPNoteEditing.swift` | 420 | champs de note, analyse XML, insertion, retrait, normalisation |
| `NotePreservationCheck.swift` | 135 | constat de préservation, lecture de note en mémoire |

- `NoteFileTransactionTests` (nouveau, `@testable`) : 8 tests sur des octets qui ne sont pas une image, constat fourni par le test (succès et appel unique du constat, constat négatif → restauration, changement avant remplacement sans constat, dossier de sauvegarde inutilisable, remplacement en échec sans temporaire laissé, journal avant remplacement, restauration prudente, dossier de sauvegarde voisin). **8/8.** Un test corrigé en cours : le diagnostic est porté par `BilanEcriture.diagnostic`, pas par l'état.
- Plafond de localisation : 5 fichiers ajoutés à 0 ; exemption `rating_write_internal_diagnostics` étendue à `XMPNoteEditing.swift` (littéraux XMP déplacés). `LocalizationLiteral*` : 3/3.
- Filtre de `quickstart.md` + localisation : **175 tests, 9 sautés, 0 échec**.

## T011 — Critères

- SC-002 : inventaire `public` avant/après, **diff vide**.
- SC-003 : tous les fichiers sous 500 lignes (max 420).
- SC-004 : `NoteFileTransaction.swift` ne mentionne ni XMP, ni segment, ni JPEG, ni codec, ni `MetadataReader` ; le codec et l'édition XMP n'ont aucun accès disque (seules occurrences : `String.insert(contentsOf:)`) ; le constat ne mentionne ni sauvegarde ni remplacement.
- Diff normalisé du code déplacé contre l'original (lignes triées, sans `private`/`static`/commentaires) : seules différences = câblage (`NoteFileTransaction.executer`, `JPEGNoteCodec.preparer`, `NotePreservationCheck.constater`, signature de la transaction, `constater(ecrit)`).

## T012 — Mutation et passe complète

Mutation dans une copie jetable du dépôt (supprimée ensuite) : garde `relu == data` avant remplacement retirée dans `NoteFileTransaction`. Détectée par 4 tests : `NoteFileTransactionTests.testAChangeBeforeReplacementSkipsTheCheck`, `NoteWriteFormatSymmetryTests.testAChangeDuringPreparationIsNotOverwritten`, `FileWriteProtectionTests.testChangementPendantPreparationNeRemplacePas`, `HEICFileWriteProtectionTests.testChangeDuringPreparationDoesNotReplace`.

Passe complète du 2026-12-15 (`./Scripts/test.sh full`, 398 s) : **2 419 réussis, 81 sautés, 0 échec**, PROFILE OK (CullingCore 493, CullingMedia 797 dont 62 sautés, MediaHubCulling 1 210 dont 19 sautés).

## T013 — Contrôle manuel

Copies synthétiques préparées hors de la photothèque, dérivées d'une image système (`/Library/User Pictures/Animals/Owl.heic`) : `/private/tmp/claude-501/s/252993071551/scratchpad/069-controle/` (`chouette.heic`, `.jpg`, `.png`, `.tif`, `modifie-ailleurs.jpg`). Réussi (auteur, `--isolated`). HEIC accepté : sonde temporaire sur une copie de `chouette.heic`, bilan `verified` (sonde retirée du dépôt).

Localisation : `XMPNoteEditing.swift` ne lève que des codes `EcritureFailure` et ne rend que du XML écrit dans le fichier ou comparé ; aucun texte n'atteint l'interface.
