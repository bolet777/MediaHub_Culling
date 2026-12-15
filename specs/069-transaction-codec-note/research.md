# Research — slice 069

## 1. Où couper la transaction

**Décision** : `RatingFileWrite.ecrire` garde les étapes qui dépendent du format (lecture initiale, détection, empreinte, contrôle du dossier de sauvegarde, préparation par le codec). Elle passe ensuite à `NoteFileTransaction.executer` les octets d'origine, les octets préparés et une fermeture de constat. La transaction fait la sauvegarde, le journal, les injections, les relectures, le remplacement, le constat et la restauration.

**Pourquoi** : l'ordre d'origine (FR-007) place la préparation avant la sauvegarde ; une préparation refusée ne crée donc aucune sauvegarde. La fermeture de constat est évaluée au même moment qu'avant (après l'injection `pendantRelecture`), donc la seconde lecture `relecture(url)` garde sa place.

**Alternatives** : transaction prenant une fermeture `preparer` — rejetée, elle mêlerait les erreurs de codec (`HEICNoteRefusal`, diagnostics) à la transaction.

## 2. Visibilité

Les fonctions déplacées passent de `private` (fichier) à `internal` seulement si un autre fichier en a besoin. Les fonctions de transaction et de constat sont regroupées dans des `enum` sans cas pour éviter les collisions de noms dans le module (`remplacer`, `bitmap`, `entropie`). Le codec expose `JPEGNoteCodec.preparer` ; ses fonctions de segments gardent leur nom propre au JPEG (`segmentsJPEG`, `SegmentJPEG`, internes car le constat les lit). Les fonctions XMP déjà internes (`champsDeNote`, `retirerChampsDeNote`, `normaliserPaquetEtranger`, `espaceMicrosoftPhoto`) gardent leur nom : TIFF, PNG, mots-clés et lecture s'en servent.

## 3. Contrôles B et C de 062

B est déjà automatisé par `NotesWriteActivationTests.testDisablingNotesStopsTheWriteHeldBeforeReplace` (crochet `DirectFileWriteProbe`). C ne l'est pas : `FileWriteModelTests.testAFileReplacedWhileTheWriteWaitsKeepsTheNewBytesAndTheLocalNote` retient l'écriture avant son lancement (sérialiseur), pas après le premier contrôle. Ajout d'un test C avec le même crochet que B.

## 4. Symétrie TIFF

Les injections de la transaction sont testées pour JPEG (`FileWriteProtectionTests`, `RatingWriteProbeTests`) et HEIC (`HEICFileWriteProtectionTests`), pas pour TIFF ni PNG. Un test paramétré joue chaque injection sur JPEG, PNG et TIFF.

## 5. Plafond de localisation

Les littéraux techniques du parseur XMP (noms de balises, motifs) ont suivi le code : l'exemption existante `rating_write_internal_diagnostics` couvre aussi `XMPNoteEditing.swift`. Les quatre autres fichiers nouveaux sont à 0 sans exemption.

## 6. Mutation

Mutation ciblée dans une copie jetable du dépôt (constitution) : retirer la garde `relu == data` avant remplacement. Attendu : les tests `pendantPreparation` échouent (fichier externe écrasé).
