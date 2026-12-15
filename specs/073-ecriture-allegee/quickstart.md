# Quickstart: Écriture de note allégée

Copies seulement. `./Scripts/run-app.sh --isolated`, bibliothèque sur un dossier de **copies** de JPEG d'appareil (24 Mpx de préférence), écriture des notes activée (menu Fichier).

Dossier de sauvegardes de l'application isolée :
`~/Library/Containers/com.mediahub.MediaHubCulling.test/Data/Library/Application Support/MediaHubCulling/write-backups`

1. **Vitesse.** Cliquer 3 ★, puis 5 ★, puis 2 ★ sur une copie : les étoiles changent tout de suite, le fichier suit sans délai perceptible ; `exiftool -XMP:Rating copie.jpg` donne 2.
2. **Pas de sauvegarde gardée.** Après ces clics, le dossier de sauvegardes ne contient aucun nouveau fichier `.octets` (noter son contenu avant l'étape 1).
3. **Image intacte.** `exiftool -a -G1 -s` sur la copie avant et après : seules les lignes de note XMP changent (et la date du fichier). Ouvrir la copie dans Aperçu : image identique.
4. **Groupe.** Sélectionner 5 copies, 4 ★ : toutes passent à 4 ★, aucun bilan, aucune sauvegarde gardée.
5. **Non-régression 072.** Noter `a.jpg` 3 ★, puis `exiftool -XMP:Rating=5 -overwrite_original a.jpg`, revenir dans Culling : 5 ★, aucun message.

Mesure (facultatif) : `CULLING_MEASURE_TESTS=1 swift test --filter NoteWriteMeasureTests` ; sur une copie d'une vraie photo : `MEDIAHUB_MEASURE_NOTE_JPEG=/chemin/photo.jpg` (la photo est copiée dans un dossier temporaire, l'original n'est jamais ouvert en écriture).

Suites : `swift test --filter 'NotePreservationCheck|FileWriteIntegration|HEICFileWriteProtection|NoteWriteFormatSymmetry|RatingWriteProbe|CompatibleNoteWrite|NoteFileTransaction|FileWriteModel|NotesWriteActivation'`.
