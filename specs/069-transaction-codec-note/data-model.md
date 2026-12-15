# Data Model — slice 069

Aucune donnée persistée nouvelle. Aucun type public nouveau.

| Unité | Visibilité | Contient | Ne connaît pas |
|---|---|---|---|
| `RatingFileWrite` | public | façade, détection de format, préparation par format, `observer`, `restaurer`, `verifierReprise` | — |
| `RatingFileWriteTypes.swift` | public | `ValeurEcrite`, `EtatEcriture`, `EcritureFailure`, `EcritureDiagnostic`, `EmpreinteFichier`, `FormatEcriture`, `PreuveFormat`, `ConstatPreservation`, `SauvegardeEcriture`, `BilanEcriture`, `InjectionEcriture`, `VerificationReprise` | — |
| `NoteFileTransaction` | interne | sauvegarde, journal, injections, relectures, remplacement, restauration | XMP, JPEG, formats |
| `JPEGNoteCodec` | interne | segments, Exif, MPF, paquet éditable, reconstruction, `JPEGStandardPacket` | disque, sauvegarde |
| `XMPNoteEditing.swift` | interne | champs de note, analyse XML, insertion, retrait, normalisation | disque, JPEG |
| `NotePreservationCheck` | interne | constat de préservation | sauvegarde, remplacement |
