# Quickstart: Clic silencieux

Copies seulement (jamais la photothèque d'origine). `./Scripts/run-app.sh --isolated`, bibliothèque sur un dossier de copies, écriture des notes activée (menu Fichier).

1. JPEG seul : cliquer 3 ★. La ligne dit « 3 étoiles » tout de suite et ne change plus. Le fichier porte 3 ★ (digiKam ou `exiftool -XMP:Rating`).
2. Changer vite 1 ★ → 4 ★ → 2 ★ : aucun message, le fichier finit à 2 ★.
3. DNG seul : noter. Aucun message d'échec ; ligne avec cadenas, détail « dans Culling ».
4. Couple JPEG + DNG : noter. Aucun bilan par fichier.
5. Groupe de 3 photos dont un DNG : noter. Bandeau : phrase de note et « Annuler », sans bilan.
6. Menu « … » : « Sans note » seulement (grisé sur une photo sans note).
7. Échec : verrouiller une copie (`chflags uchg copie.jpg`), noter. « Échec d'écriture » + « Réessayer » ; déverrouiller (`chflags nouchg`), réessayer : ligne neutre.

Suites : `swift test --filter 'NoteCompact|InspectorNote|InspectorModels|NotesWriteActivation|NoteDisplayFlow|CapturePairWriteReport|GroupActionModel|FileWriteModel|DecisionPanelState'`.
