# Quickstart — slice 069

## Tests ciblés

```bash
swift test --filter 'RatingWriteProbe|HEICFileWriteProtection|HEICGainMapFamily|HEICWriteProbe|HEICRealCopyValidation|FileWriteProtection|FileWriteIntegration|FileWriteConclusion|FileWriteFreshness|CapturePairWrite|CompatibleNoteWrite|FileWriteModel|NotesWriteActivation|KeywordFileWrite|KeywordWriteActivation|PickLabelFile|PickWriteModel|RatingMetadata|RatingDemoFixtures|RatingFixtureExport|FileWriteFixtureExport|NoteFileTransaction|NoteWriteFormatSymmetry'
```

Inventaire public (diff vide attendu) :

```bash
cat Sources/CullingMedia/RatingFileWrite*.swift Sources/CullingMedia/NoteFileTransaction.swift Sources/CullingMedia/JPEGNoteCodec.swift Sources/CullingMedia/XMPNoteEditing.swift Sources/CullingMedia/NotePreservationCheck.swift 2>/dev/null | grep -E '^\s*public ' | sed -E 's/^ +//' | sort
```

## Contrôle manuel (audit)

Sur **copies temporaires uniquement**, jamais sur un original : `./Scripts/run-app.sh --isolated`, bibliothèque de test contenant un JPEG, un HEIC, un PNG et un TIFF. Activer l'écriture des notes, puis pour chaque format : poser une note, la remplacer, la retirer. Provoquer un refus : modifier un fichier hors de l'application (par exemple avec Aperçu) puis noter sans resynchroniser ; attendu « modifié ailleurs ».
