# 023 — Tranche « HEIC à carte de gain, XMP sans marge »

Cadrage court. Statut : **livrée le 2026-12-04 avec réserves ; livraison acceptée par l'utilisateur, checklist manuelle sur copies non rapportée/non exécutée**, distincte des 1 472 tests et des essais de l'agent sur trois copies. Les vérifications sur trois copies temporaires de HEIC réels ont passé, l'amendement 2.4.0 est appliqué à la constitution, le HEIC passe par les protections de la 022 et le filtre d'extensions accepte `jpg`, `jpeg` et `heic`. Aucun original n'a été écrit, aucun commit, aucun push. Pas de validation manuelle rapportée.

## Famille visée

Famille observée sur 36 fichiers de l'échantillon D2 (49 fichiers HEIC lus, comptes valables pour cet échantillon seulement) :

- `ftyp meta mdat`, `mdat` unique et dernier ; marques dont `tmap` et `MiHB` ; `iloc` v1 ; grille principale ; carte de gain rattachée (`tmap`, `auxl`, groupe `altr`).
- XMP de la carte de gain à part, et XMP de l'image principale **sans `xpacket` ni marge**, parfois absent.
- Un Exif lié à plusieurs images.

## Ce que la tranche fait

Une seule écriture : **`xmp:Rating`** dans l'item XMP de l'image principale. Attribution, remplacement, effacement (absence du champ, jamais 0 ni −1).

| Chemin | Condition | Effet sur les octets |
|---|---|---|
| `inPlace` | la nouvelle forme tient dans l'item (marge de `xpacket` ou même longueur) | seuls les octets de l'item XMP changent |
| `relocated` | l'item XMP grandit | les nouveaux octets de l'item sont ajoutés à la fin de `mdat`, l'entrée `iloc` est repointée, l'ancienne étendue est mise à zéro, la taille de `mdat` est corrigée |
| `created` | l'image principale n'a pas d'item XMP | un item `mime` est créé (`infe`, `cdsc`, entrée `iloc`), `meta` grandit, tous les décalages `iloc` de `mdat` augmentent de la même valeur, l'item est ajouté à la fin de `mdat` |
| `unchanged` | la note voulue est déjà celle du fichier | aucune écriture |

Microsoft (`RatingPercent`) et ACDSee : modifiés ou retirés seulement s'ils sont déjà dans l'XMP et concordants ; jamais créés. Un XMP qui se contredit est refusé.

## Ce qui refuse avant toute écriture

Conteneur non compris (marques, boîtes, `iloc` hors v0/v1 à étendue unique, propriétés hors liste, profondeur ≠ 8 bits), deux XMP rattachés à l'image principale, XMP partagé avec une image hors du groupe `altr` de la principale, XMP hors forme minimale (commentaire, CDATA, DOCTYPE, note en attribut, URI inconnue, doublon), note discordante, **toute note Exif (`Rating` 0x4746, `RatingPercent` 0x4749) dans n'importe quel IFD parcouru**, débordement d'un champ de taille, échec de la vérification en mémoire. Les messages sont en français, un par code.

## Vérification avant le moindre octet sur disque

En mémoire : octets conservés à leur position décalée (indépendamment de l'interprétation), items XMP/Exif/images/auxiliaires identiques par somme SHA-256, références, groupes `altr`, propriétés, `ftyp`, XMP égal hors note. Le lecteur d'analyse est le même que celui de l'écriture : ce n'est pas une indépendance. Les contrôles ExifTool 13.36, ImageIO (pixels, carte de gain) et le lecteur de l'application sont des tests, pas des garanties.

## Amendement D1 adapté (version 2.4.0, **appliquée le 2026-12-04**)

Texte ajouté à l'exception de l'article III de `.specify/memory/constitution.md`, après le texte de la version 2.3.0 :

> Pour un HEIC dont la structure est prise en charge, l'application peut écrire ou retirer la note dans l'item XMP de l'image principale, y compris en le faisant grandir ou en le créant, à condition que tous les autres octets du fichier soient conservés (aux seuls décalages et tailles de conteneur près), que les données auxiliaires, la carte de gain et les métadonnées hors note soient inchangées, et que le résultat soit vérifié avant le remplacement du fichier. Les champs `Rating` et `RatingPercent` d'un item Exif ne sont jamais modifiés : un fichier qui en porte est refusé. Un champ Microsoft ou ACDSee absent n'est pas créé. Un fichier dont les notes se contredisent ou dont la structure n'est pas comprise est refusé avant toute écriture. Pour un JPEG, la règle actuelle reste.

Différences avec le texte précédent : la clause « n'a pas de place dans le XMP » est supprimée (croissance et création permises) ; les champs Exif ne sont plus modifiés, ils bloquent ; la conservation des octets, des données auxiliaires et de la vérification préalable est écrite.

## Preuves sur copies réelles (3 fichiers, lecture des originaux seule)

Trois HEIC des dossiers désignés ont été copiés dans un dossier temporaire ; seules les copies ont été écrites ; les trois originaux ont la même empreinte SHA-256 avant et après.

- Copie 1 (sans carte de gain, XMP et Exif attachés à l'image principale et à une grille) : admise, XMP présent, chemin `inPlace`.
- Copie 2 (carte de gain, XMP présent, Exif et XMP attachés à l'image principale et à sa vue alternative) : admise, chemin `relocated` puis `inPlace`.
- Copie 3 (carte de gain, pas d'XMP pour l'image principale, XMP de la carte seul) : admise, chemin `created` puis `inPlace`.
- Pour chacune : cinq étapes (3, 5, effacement, 2, effacement), vérification en mémoire sans écart, pixels décodés et carte de gain décodée identiques, ExifTool lit la même note et les mêmes balises hors note (232 à 275), lecteur de l'application d'accord. Par la voie de production (`RatingFileWrite.ecrire`) : écritures vérifiées, restauration d'une écriture unique qui rend les octets d'origine à l'identique.
- Ces trois fichiers prouvent ces trois formes, pas la population. Aucun comptage plus large n'a été fait.

## Limites connues

- Trois fichiers réels seulement ont été écrits (sur copies). Ceux qui ont une autre structure (profondeur au-delà de 8 bits, propriétés hors liste, deux XMP pour l'image principale, XMP partagé hors du groupe `altr`) sont refusés avec un message ; la part refusée de la bibliothèque n'est pas chiffrée.
- Les spécimens ImageIO (carte de gain incluse) sont de vrais HEIC décodables, mais ne sont pas des fichiers d'appareil.
- L'affichage de l'application lit le trio XMP seulement : une note Exif seule ou discordante lui serait invisible, d'où le refus des fichiers à note Exif.
- Intégration à la 022 faite : format détecté par les octets, préservation HEIC dans `constater` et dans la reprise, restauration, messages (« Format refusé » pour une structure non comprise, « La vérification a échoué » pour une note Exif, une note discordante ou un contrôle en échec), filtre d'extensions `jpg`, `jpeg`, `heic`.

## Checklist d'essai sur copies (non rapportée, non exécutée)

1. Copier trois HEIC dans un dossier de travail, jamais l'original. Lancer `./Scripts/run-app.sh`, ajouter ce dossier de copies.
2. Autoriser l'écriture pour ce dossier de copies seulement (choix distinct de la lecture).
3. Sur une copie, mettre 4 étoiles : la ligne passe à « Écriture vérifiée ». Mettre 2, puis « Sans note » (0) : l'étoile disparaît, elle n'est pas remplacée par 0.
4. « Annuler l'écriture » : les octets d'avant cette écriture reviennent. Une modification externe de la copie est conservée.
5. Une copie à note Exif, un HEIC simple sans `iref` ou un PNG : « Format refusé. » ou « La vérification a échoué. », la note reste locale, le fichier est inchangé.
6. Comparer avec ExifTool (`exiftool -a -G1 -Rating`) et, si possible, dans l'application qui sert à lire ces photos.
