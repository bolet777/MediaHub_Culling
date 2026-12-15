# Quickstart: Règle unique de relecture

Copies seulement. `./Scripts/run-app.sh --isolated`, bibliothèque sur un dossier de copies, écriture des notes activée (menu Fichier). `exiftool` pour changer une note « ailleurs » (`-overwrite_original`, sans `-P` pour que la date change).

1. **Note changée ailleurs, Culling au repos.** Noter `a.jpg` 3 ★ dans Culling. Quitter le focus, `exiftool -XMP:Rating=5 -overwrite_original a.jpg`, revenir dans Culling : 5 ★, aucun message.
2. **Écriture désactivée.** Désactiver l'écriture des notes (menu Fichier). Noter `b.jpg` 2 ★ (cadenas). `exiftool -XMP:Rating=4 …b.jpg`, revenir : 4 ★, aucun conflit.
3. **Annexe ignorée.** `c.jpg` à 1 ★ (`exiftool -XMP:Rating=1 -overwrite_original c.jpg`), puis un annexe à 5 ★ à côté : `exiftool -XMP:Rating=5 -o c.jpg.xmp c.jpg`. Revenir dans Culling : 1 ★. Noter 3 ★ : `c.jpg` passe à 3 ★, `c.jpg.xmp` est inchangé.
4. **Ancien conflit.** Si le catalogue de test avait une photo « Notes en conflit » avant 072, elle montre maintenant la note du fichier.
5. **Clics rapides** 1 → 4 → 2 sur un JPEG : le fichier finit à 2 ★, aucun message (non-régression 071).

Suites : `swift test --filter 'RatingSync|FileRating|ExternalRating|CatalogRating|RatingConflictMigration|NoteWriteRule|NotesWriteActivation|FileWriteModel|NoteCompact|InspectorNote|LocalizationCatalog'`.
