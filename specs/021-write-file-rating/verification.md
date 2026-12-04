# Vérification : écriture de la note dans un JPEG synthétique

**Date** : 2026-12-04. **Statut** : close le 2026-12-04, avec les réserves de la section 10. Les essais automatisés sont les sections 7 et 8. La validation manuelle, distincte, est la section 10.

La commande d'ouverture reste `./Scripts/run-app.sh`. L'application n'a pas été lancée. Aucune bibliothèque, aucun original, aucun sidecar personnel, aucun catalogue.

## 1. Essai lancé

`swift test --filter RatingWriteProbeTests`, le 2026-12-04 : **13 tests, 0 échec**. Pas de passe complète. La seconde lecture est ExifTool 13.36, déjà présent à `/opt/homebrew/bin/exiftool`, ni installé ni mis à jour. Les images sont fabriquées dans le dossier temporaire du système et supprimées par le test.

## 2. JPEG accepté

`PreuveFormat.format` vaut `jpeg` et `PreuveFormat.acceptee` vaut vrai seulement quand `EtatEcriture.kind` vaut `verified`. Les cinq constats sont alors `identique` :

- la note relue par le lecteur de l'application et par ExifTool ;
- les pixels décodés ;
- l'entropie du scan JPEG, octet pour octet, sans réencodage ;
- le nombre de segments SOS ;
- les segments autres que le XMP standard, plus le texte XMP privé de ses champs de note.

Une enveloppe XMP créée pour porter seulement la note ne compte pas comme métadonnée étrangère. Le segment XMP déjà présent est remplacé sur place. La sauvegarde est hors du dossier de la photo. Aucun `nom.ext.xmp` et aucun fichier temporaire d'écriture ne restent dans ce dossier.

Cas couverts, tous vérifiés : JPEG sans XMP noté 4 ; JPEG avec XMP, mot-clé, personne, `ISOSpeedRatings`, lieu, IPTC et orientation EXIF, noté 5 ; champs concordants `xmp:Rating` 3, `MicrosoftPhoto:Rating` 50 et ACDSee 3 réécrits en 1. L'URI écrite est `http://ns.microsoft.com/photo/1.0`, sans barre finale. ExifTool ne signale pas d'URI incorrecte et nomme ce champ `XMP-microsoft:RatingPercent`. Les pourcentages 1, 25, 50, 75 et 99 correspondent à 1 à 5 étoiles. Un attribut `xmp:Rating` devient un élément. L'effacement d'une note concordante retire aussi Microsoft et ACDSee et laisse le mot-clé. L'effacement d'un fichier déjà sans note laisse les octets identiques. Zéro est remplacé par 2. Un rejet −1 est effacé, sans écrire −1 ni 0. Le remplacement de 2 par 5 laisse le hors-XMP du fichier d'origine.

`ValeurEcrite` refuse 0, −1 et 6.

## 3. Refus, erreur, restauration

Octets inchangés, `PreuveFormat.acceptee` faux :

- PNG et HEIC : `formatRefused` ;
- fichier illisible : `unreadable` ;
- sauvegarde demandée dans le dossier de la photo : `access` ;
- date ou contenu changé depuis l'empreinte : `externalChange`, pas de remplacement ;
- Microsoft discordant, ACDSee discordant, deux `xmp:Rating`, texte invalide, `xmp:RatingPercent`, préfixe inconnu, `Rating` ou `RatingPercent` EXIF, XMP étendu, deux paquets XMP, plus d'un scan, segment MPF : `preservation`. L'effacement de ces fichiers est refusé aussi.

Interruption avant remplacement : octets inchangés, sauvegarde hors du dossier, `restaurable` faux. Interruption après remplacement : octets d'origine restaurés, `restaurable` faux. Vérification en échec après remplacement : restauration avant de conclure. `restaurer` après un succès remet les octets et `EtatEcriture.kind` à `local`. Si le fichier a changé entre-temps, `restaurer` refuse et laisse les octets actuels.

## 4. Ce que l'essai ne prouve pas

Aucun contrôle manuel. Aucune copie réelle. Aucun paquet XMP écrit par un appareil ou par digiKam : le remplissage, un profil de couleur, un aperçu et un JPEG progressif restent dehors. Un JPEG progressif ou un APP2 `MPF` est refusé avant remplacement.

`imagesAuxiliaires` vaut `identique` parce que ces JPEG n'ont qu'un segment SOS, avant et après. Ils n'ont ni image auxiliaire ni HDR. Ce constat n'est pas une validation HDR. PNG et HEIC restent `formatRefused`. DNG, GIF et WebP ne sont pas dans l'essai.

`MicrosoftPhoto:Rating` suit l'URI `http://ns.microsoft.com/photo/1.0`. ExifTool l'affiche comme `RatingPercent`, avec les valeurs 1, 25, 50, 75 et 99. Une fixture qui provoque l'avertissement « incorrect URI » ne compte pas comme une preuve, même si les deux lectures annoncent la même étoile. `xmp:RatingPercent` et le `RatingPercent` EXIF restent des refus.

L'acceptation du JPEG synthétique n'ouvre ni le geste, ni le droit d'écriture, ni l'amendement.

## 5. Deux copies, le 2026-12-04

Le dossier autorisé a été parcouru sans suivre les liens. 52 JPEG. 30 ont un seul paquet XMP standard, un seul scan, ni XMP étendu, ni MPF, ni note EXIF, et des champs de note absents ou concordants. 21 sont dans le même cas sans paquet XMP. Un JPEG à cinq scans a été écarté. Aucun XMP n'a été fabriqué : les deux fichiers retenus, JPEG-A et JPEG-B, portent déjà leur situation. Ni l'un ni l'autre n'a de sidecar ni de champ de note. JPEG-A déclare l'URI Microsoft Photo officielle, sans barre finale. Les fixtures utilisaient déjà cette URI ; elles n'ont pas été refaites.

Les originaux, avant et après : SHA-256, taille, date de modification, mode et empreinte des attributs étendus identiques. Les sidecars candidats restent absents. L'inventaire des dossiers parents est inchangé. Aucune image n'a été copiée dans le dépôt. Les copies et les fichiers de l'essai ont été supprimés.

JPEG-B, sans XMP. Attribution à 4, modification à 2, effacement, puis trois restaurations. Chaque écriture est `verified`. L'application et ExifTool lisent 4, puis 2, puis l'absence. Pas d'avertissement d'URI. Aucun `RatingPercent` Microsoft n'est créé. L'entropie du scan, les segments hors XMP et le texte XMP privé de la note restent identiques, y compris dans un contrôle séparé du mécanisme. L'effacement laisse une enveloppe que l'application ne signale plus comme XMP ; la restauration finale rend les octets d'origine. `restaurer` renvoie `local` trois fois.

JPEG-A, XMP embarqué de douze `rdf:Description`. La première décrit les régions Microsoft. Le préfixe `xmp` est déclaré sur la douzième. L'attribution à 4 échoue en `preservation` : la note est `modifie`, les quatre autres constats sont `identique`, puis les octets d'origine sont remis. Aucune restauration explicite, puisqu'aucune écriture n'est `verified`. ExifTool lit 4 sur le paquet modifié ; l'application ne voit plus le XMP et ne lit pas la note. Le même paquet, modifié seulement pour placer `<xmp:Rating>4</xmp:Rating>` dans la description qui déclare `xmlns:xmp`, est lu 4 par les deux, sans avertissement d'URI, avec le même nombre de mots-clés et de personnes qu'avant, et les octets hors XMP inchangés. Ce placement a été fait sur une copie, pas par le mécanisme.

Sur des dérivés des deux copies : deux scans, un APP2 `MPF` et un XMP étendu sont refusés en `preservation`, octets inchangés. Ce ne sont pas les fichiers écartés du dossier. Aucun JPEG noté du dossier n'est entré dans l'essai : la réécriture concordante de Microsoft et d'ACDSee reste celle de la fixture. `imagesAuxiliaires` identique veut dire un seul SOS. Pas de validation HDR. PNG, HEIC, DNG, sidecar et catalogue restent dehors. Pas d'intégration.

## 6. Insertion corrigée, mêmes copies

La note va dans la description qui déclare elle-même l'URI `http://ns.adobe.com/xap/1.0/`, avec le préfixe lié à cette URI. Sinon une description neuve porte la déclaration. Les autres descriptions ne sont pas réécrites. `RatingWriteProbeTests` : 15 tests, 0 échec, dont plusieurs descriptions, un préfixe autre que `xmp`, une déclaration locale, une note déjà présente en attribut ou en élément.

Le même couple, relu : JPEG-A passe à 4, puis à 2, puis à l'absence, chaque fois `verified`. L'application et ExifTool s'accordent. Les 8 mots-clés et les 4 personnes restent lus, régions interprétées. L'entropie et les octets hors XMP restent identiques, contrôle séparé compris. Trois `restaurer` renvoient `local` et les octets d'origine. JPEG-B refait le même parcours avec succès. Les dérivés à deux scans, MPF et XMP étendu restent refusés. Originaux et sidecars inchangés, mêmes contrôles qu'en section 5. Copies supprimées. Pas d'intégration.

## 7. Jalon consigné

Le 2026-12-04, les essais de l'agent concluent le jalon JPEG de la slice : images fabriquées, puis JPEG-A et JPEG-B sur copies temporaires, après la correction d'insertion. `RatingWriteProbeTests` : 15 tests, 0 échec. Les deux copies atteignent `verified` pour l'attribution, la modification et l'effacement, avec restauration jusqu'aux octets d'origine. JPEG-A conserve 8 mots-clés et 4 personnes. Les originaux sont inchangés.

Ce jalon n'est pas une validation manuelle. Aucun contrôle graphique n'a été fait. L'intégration qui suit est la section 8. Les limites des sections 4 et 6 restent : un seul SOS ne valide pas le HDR ; aucun JPEG déjà noté par Microsoft ou ACDSee n'était dans le couple ; PNG et HEIC restent refusés ; l'échantillon de six fichiers n'a pas eu lieu.

## 8. Intégration, le 2026-12-04

Le geste « Écrire dans le fichier » et « Annuler l'écriture » sont dans le panneau d'une seule photo. `rate` et `releaseNote` n'écrivent pas. Un second clic pendant qu'une écriture est lancée ne crée pas une seconde tâche : le drapeau est posé avant `Task.detached`. L'écriture, la restauration, la découverte et l'indexation des mots-clés passent par le même verrou.

Une restauration est journalisée `pending`, intention `restore`, avant le remplacement. Une coupure après les octets remis reprend sur le même identifiant, sans départ. Une coupure avant le remplacement rend l'état `verified` et ne touche pas au fichier. Une troisième version n'est pas écrasée et n'est pas adoptée : la découverte suivante peut encore appliquer R13.

La ligne `verified` dit « n étoiles écrites dans le fichier » ou « Sans note écrit dans le fichier ». Une valeur locale différente, une absence d'intention et un effacement ont trois phrases distinctes. Revenir à la valeur écrite retire l'écart. Une taille ou une date déjà en mémoire dit si le fichier a changé. L'affichage ne hache pas la bibliothèque et ne fabrique pas `verified`.

`xmp:Rating` peut être créé. Microsoft et ACDSee ne sont réécrits que s'ils sont déjà là et concordants. La seconde lecture livrée est `MetadataReader`. ExifTool reste dans `RatingWriteProbeTests`.

Tests ajoutés : `FileWriteCatalogTests` (migration, signet d'écriture distinct), `FileWriteIntegrationTests` (même photo, décision, collection, indicateurs périmés, reprise de restauration, verrou), `FileWriteModelTests` (libellé, second clic), `FileWriteProtectionTests` (temporaire exact, revalidation, reprise qui relit). `KeywordRefreshTests` range le résultat plus récent par le catalogue pendant que la lecture ancienne est suspendue : une seconde découverte attendrait le même verrou. L'attente de cette lecture est bornée à 10 s.

Passe complète du 2026-12-04, statut 0, journal `/tmp/culling-021-full-2.log` : **1 422 tests** (MediaHubCullingTests 595, CullingMediaTests 485, CullingCoreTests 342), **43 ignorés**, 0 échec. Une passe précédente, interrompue, puis une passe au statut 1 (index de `v6-src-person` décalé par `v12`) ne comptent pas. `swift build` le même jour : statut 0. Cette passe est antérieure au libellé de la section 9 et n'est pas relancée pour la clôture documentaire. T012 reste ouverte. La clôture est la section 10.

## 9. Libellé, le 2026-12-04

Signalement : après 4 étoiles écrites, note locale 2, puis note locale 4, la ligne annonce encore une différence.

Avant le changement de comparaison, `testWrittenFourThenLocalTwoThenLocalFourClearsTheDifference` (06:23:30, statut 1, 2 échecs) a laissé passer les assertions de cette séquence. `selectedFileWriteCaption` à l'intention 4 est « 4 étoiles écrites dans le fichier. » À l'intention 2, la phrase de différence est présente. `selectedNoteCaption` ne contient pas « Différente » à 4, la contient à 2, et ne la contient plus au retour à 4. Les deux échecs viennent ensuite : ligne 103, `releaseNote`, obtenu « 4 étoiles écrites dans le fichier. La note de Culling est différente. », attendu « … Culling n'a pas d'intention. » ; ligne 112, `rate(nil)`, même obtenu, attendu « … La note de Culling est un effacement. » `selectedNoteCaption` après `releaseNote` n'est pas dans les échecs. Le test ne lit pas `selectedNoteCaption` après `rate(nil)`.

La séquence signalée n'est pas reproduite une fois `ratings` à 4 et `ratingClears` vide. La comparaison modifiée change le texte de l'absence et de l'effacement sur `selectedFileWriteCaption`. Avec une valeur et sans ligne d'effacement, 4 contre 4 et 2 contre 4 donnent le même texte qu'avant. Le test n'a pas laissé un effacement résiduel. Aucune cause du signalement n'est établie.

Après le changement, `FileWriteModelTests` : 3 tests, 0 échec (06:25). Pas de nouvelle passe complète. Le bilan de la section 8 reste antérieur. La validation manuelle de la séquence est la section 10.

## 10. Validation manuelle, le 2026-12-04

Cyril confirme le retest réel 4 → 2 → 4 : après 4 étoiles écrites, la note locale 2, puis la note locale 4, la ligne n'annonce plus de différence. Cette confirmation est distincte des tests des sections 8 et 9.

Les autres gestes de `quickstart.md` ne sont pas rapportés : l'annulation sur un fichier intact, le refus de `format-refuse.png`, et l'invariance de la décision. Ils ne sont pas présentés comme réussis.

Réserves maintenues. JPEG dont la structure est prise en charge seulement. PNG, HEIC, DNG, GIF et WebP refusés. Un seul segment SOS ne valide ni le HDR ni une image auxiliaire. Aucun JPEG déjà noté par Microsoft ou ACDSee n'était dans l'essai des deux copies. T012, l'échantillon de six fichiers, n'a pas eu lieu. Aucune photothèque personnelle n'a été écrite pour cette validation. La slice est close avec ces réserves.
