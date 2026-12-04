# Contrat — amendement et sandbox, appliqués le 2026-12-04

Le texte 2.3.0 est dans `.specify/memory/constitution.md`. `Config/MediaHubCulling.entitlements` porte `com.apple.security.files.user-selected.read-write`. Le commentaire de synchronisation en tête de la constitution se retire avant un commit de ce fichier. `docs/02-architecture.md`, section 4, dit encore « lecture seule » et n'est pas réécrit. Aucun fichier n'est créé à côté de la photo.

Version proposée : **2.3.0**, MINOR. Les phrases actuelles des principes III, IV et V restent. Une exception bornée s'y ajoute. La date d'amendement sera le jour où ce texte sera écrit dans la constitution, pas le jour de cette proposition. Le rapport de synchronisation prévu par la constitution se rédige ce jour-là et se retire avant un commit de la constitution.

## Principe III — paragraphe ajouté à la fin, phrases actuelles conservées

> Exception limitée à la note, version 2.3.0. Elle s'ajoute aux phrases ci-dessus, qui restent. Sur un geste explicite, distinct du fait de noter dans Culling, l'application peut modifier un JPEG dont la structure est prise en charge, et seulement la note demandée. La valeur écrite est `xmp:Rating` de 1 à 5, ou l'absence d'étoile pour « Sans note ». L'absence n'est pas un rejet. Les champs de note déjà présents et concordants, `MicrosoftPhoto:Rating` et `acdsee:rating`, suivent cette valeur. Un champ de note absent n'est pas créé. Un champ discordant, un `Rating` EXIF, un `RatingPercent`, ou une autre famille de note bloque ce fichier. L'écriture ne modifie pas les pixels, le contenu compressé du scan, les mots-clés, les personnes, l'orientation, la couleur, ni les autres métadonnées. PNG, HEIC, DNG, GIF, WebP et tout JPEG dont la structure n'est pas prise en charge sont refusés. Aucun sidecar n'est créé ni réécrit. Le catalogue digiKam n'est pas ouvert. Un échec, un accès refusé ou une relecture différente n'est pas présenté comme une note écrite dans le fichier. La note enregistrée dans Culling et l'état d'écriture du fichier restent deux faits distincts. Toute autre écriture dans un dossier de photos reste interdite sans une décision explicite nouvelle.

Un JPEG pris en charge a exactement un scan, au plus un paquet XMP standard `http://ns.adobe.com/xap/1.0/\0`, pas de XMP étendu, pas de segment APP2 `MPF`, pas de note EXIF. `imagesAuxiliaires` identique sur ce scan unique ne valide ni le HDR ni une image auxiliaire.

## Principe IV — phrase ajoutée

> Une relecture de fichier ne remplace pas une note posée dans Culling ni un effacement explicite de cette note. L'état d'écriture du fichier ne change pas cette note.

## Principe V — phrase ajoutée

La phrase de la slice 019 qui qualifiait un sidecar de note de création explicite est retirée de la proposition.

> Le geste d'écriture de note n'est pas une création de fichier. Il modifie le JPEG déjà présent, dans la slice qui l'autorise, après un droit d'écriture distinct. Un format refusé ne crée aucun fichier à côté de la photo.

## Contrainte technique — phrase remplacée

Phrase actuelle :

> L'application est sandboxée. Les dossiers de photos sont ceux que l'utilisateur choisit, en lecture seule (`docs/02-architecture.md`, section 4).

Phrase proposée :

> L'application est sandboxée. Les dossiers de photos sont ceux que l'utilisateur choisit. Le signet de parcours reste en lecture seule. L'écriture d'une note exige le droit `com.apple.security.files.user-selected.read-write` et un signet nouveau, créé sans l'option de lecture seule, conservé à part du signet de parcours (`docs/02-architecture.md`, section 4).

La ligne de version proposée, le jour de l'écriture dans la constitution : `**Version**: 2.3.0 | **Ratified**: 2026-12-01 | **Last Amended**: <ce jour>`.

## Sandbox minimale

`com.apple.security.app-sandbox` reste. `com.apple.security.files.bookmarks.app-scope` reste.

Dans `Config/MediaHubCulling.entitlements`, la clé `com.apple.security.files.user-selected.read-only` est retirée. La clé `com.apple.security.files.user-selected.read-write` est ajoutée, valeur vraie. Aucune autre clé : pas de dossier Téléchargements, pas d'exception temporaire, pas d'accès à tous les fichiers.

Ce droit ne transforme pas les signets déjà enregistrés. `SystemFolderAccess.makeGrant` continue de passer `.securityScopeAllowOnlyReadAccess` pour le parcours. Une méthode distincte crée un signet d'écriture, sans cette option, seulement après un choix explicite du dossier pour l'écriture. Il est stocké à part, colonne nullable `src_root.write_bookmark`. La colonne `bookmark` n'est pas réécrite. Tant que `write_bookmark` est vide, le geste répond `access` et n'ouvre pas le fichier en écriture.

## Porte

L'interface, la migration et toute écriture depuis l'application attendent l'acceptation de ce texte et de ce changement de sandbox, ensemble. L'essai JPEG déjà fait ne les applique pas. W01 et W02 restent ouvertes.
