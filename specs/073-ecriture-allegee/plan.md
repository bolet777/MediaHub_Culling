# Implementation Plan: Écriture de note allégée

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

## Technical Context

Swift 6, macOS. Cibles touchées : `CullingMedia` (codec JPEG, constat, transaction, coordination), `MediaHubCulling` (exécution de l'écriture, file, modèle). Aucune migration, aucun texte visible nouveau.

## Constitution Check

- III Originaux : mêmes garanties de préservation (octets), relecture de la note, remise de l'original après échec. ✅
- IV Familles : inchangé. ✅
- V Fil principal : l'écriture reste hors du fil d'interface ; elle est plus courte. ✅
- VIII Taille : aucun fichier ne grossit au-delà de son plafond ; `MediaHubCullingApp.swift` perd la restauration. ✅

## Changements

1. `JPEGNoteCodec.segmentsJPEG` : fin de scan par `memchr`.
2. `NotePreservationCheck.constater` : une analyse par côté ; pixels déduits ; décodage retiré.
3. `MetadataReader.readImageData` : lecture ImageIO depuis les octets (HEIC : lecture convenue du conteneur), sans fichier temporaire.
4. `EmpreinteFichier.somme` optionnelle ; `ecrire` compare l'empreinte aux octets lus ; `DirectFileWriteExecution.replace` ne calcule plus `RatingFileWrite.observer`.
5. `BilanEcriture` porte les octets confirmés ; `FileWriteCoordination.conclure` les réutilise.
6. `FileWriteCoordination.ecrireUnePhoto` efface la sauvegarde après une issue enregistrée vérifiée ou remise.
7. Retrait de la restauration manuelle.
8. `NoteWriteMeasureTests`.

## Risques

- Lecture de note depuis les octets différente de la lecture par fichier : couverte par les tests de symétrie des formats (JPEG, PNG, TIFF, HEIC).
- Effacement prématuré de la sauvegarde : tests de reprise après coupure (`FileWriteIntegrationTests`, `RatingWriteProbeTests`).
