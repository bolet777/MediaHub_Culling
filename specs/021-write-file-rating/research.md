# Recherche — 021 écrire la note dans le fichier

Date : 2026-12-04. Aucun fichier image ouvert. Aucune copie. Les constats chiffrés restent ceux du 2026-12-03.

## Décisions

### Ne pas rouvrir l'inspection

Les effectifs, les champs et l'essai ImageIO sur fichiers neufs sont [019-star-filter/research.md](../019-star-filter/research.md), sections 1, 2 et 7. Les effets sur l'identité, les indicateurs et le rapprochement sont la section 6. L'amendement non appliqué est la section 8. Rien de ces sections n'est recopié ici.

### Écriture intégrée ou refus

| Format | Constat déjà écrit | Décision de cette slice |
|---|---|---|
| JPEG | Candidat, conteneur réécrit par la voie qui relit la note. Pixels décodés insuffisants. | Premier format à prouver sur copie réelle. Accepté seulement si le compte rendu dit ce qui est préservé, y compris le contenu compressé. |
| PNG | La voie qui préserve le fichier n'écrit pas la note. | Refusé tant qu'un essai ne montre pas une note relue sans perdre le reste. Pas de sidecar à la place. |
| HEIC | La voie qui relit la note réécrit le conteneur. L'essai neuf n'avait pas d'image auxiliaire. | Refusé tant qu'une copie réelle avec HDR ou image auxiliaire n'a pas été contrôlée. Pas de sidecar à la place. |
| DNG, GIF, WebP | Hors du premier périmètre de la 019. | Restent hors de cet essai. |

W04 disait « sidecar ou refus » pour PNG et HEIC. Cette slice retient le refus. Le sidecar n'est pas un repli.

### Ce qui est vérifiable

Une image visuellement identique ne prouve pas le conteneur. Le compte rendu doit distinguer :

- note relue par le lecteur de l'application et par `exiftool`, déjà installé, sans le mettre à jour ;
- pixels décodés ;
- contenu compressé : identique, réécrit, ou non comparé ;
- nombre d'images et présence d'une image auxiliaire ou d'une carte de gain lorsque la source en avait ;
- orientation, couleur, mots-clés, personnes, et tout champ qui n'est pas la note ;
- ce qui n'a pas pu être comparé, écrit comme non vérifié.

`exiftool` n'est pas lancé pendant cette préparation.

### « Sans note » et champs déjà présents

La règle de lecture ne change pas. À l'écriture :

- 1 à 5 écrit cette valeur dans `xmp:Rating` ;
- « Sans note » retire l'étoile ou écrit la valeur lue comme absence. Jamais la valeur de rejet ;
- `MicrosoftPhoto:Rating` et `acdsee:rating` sont mis à jour seulement s'ils sont déjà là et concordent avec l'ancienne note. S'ils manquent, ils ne sont pas créés. S'ils discordent, le fichier est refusé. L'URI du schéma est `http://ns.microsoft.com/photo/1.0`, sans barre finale (ExifTool, `XMP.pm`). La propriété s'appelle `Rating`. C'est un pourcentage : 1, 25, 50, 75 et 99 pour 1 à 5 étoiles. ExifTool la nomme `RatingPercent`. `xmp:RatingPercent` est un autre champ, non standard, et bloque l'écriture, comme `Rating` et `RatingPercent` EXIF ;
- `Rating` et `RatingPercent` EXIF, non lus, bloquent le fichier s'ils sont présents, plutôt que de laisser une seconde note ;
- un JPEG qui n'a pas exactement un scan, un XMP étendu, ou un segment APP2 `MPF` (image auxiliaire) est refusé. Le HDR n'est pas validé ;
- `ISOSpeedRatings` n'est pas une note et n'est pas modifié.

### Sauvegarde, identité, indicateurs

La sauvegarde n'est pas un fichier à côté de la photo. Elle vit dans le dossier temporaire de l'essai, puis, pour le geste, dans le conteneur de l'application. Le remplacement vise un fichier temporaire dans le même dossier que la copie, puis un renommage lorsque le support le permet. Sinon le compte rendu dit que le remplacement n'est pas atomique et n'est pas proposé pour un original.

Écrire change la taille et la date. Le même chemin, sans disparition, reste la même photo : décisions et note locale demeurent. Les indicateurs techniques deviennent à recalculer. Un rapprochement ultérieur doit comparer la taille et la date nouvelles. Relire les mots-clés après ce changement n'est sain que si l'essai a montré qu'ils sont encore là.

### Droit minimal, non appliqué

Aujourd'hui : `files.user-selected.read-only` et des signets d'application. Le texte exact et le diff de sandbox sont [contracts/amendement.md](contracts/amendement.md) : clé `read-write`, signet nouveau `write_bookmark`, signet de parcours inchangé. `Config/MediaHubCulling.entitlements` n'est pas édité.

### Suite préparée le 2026-12-04, non exécutée

Le jalon JPEG est [verification.md](verification.md), section 7 : essais de l'agent, pas une validation manuelle. La suite est le geste explicite, la sauvegarde dans le conteneur, la vérification, la restauration, les conflits, et le maintien du même `src_asset.id` après `replaceItemAt`, avec invalidation des indicateurs par la taille et la date. Elle attend l'acceptation conjointe de l'amendement et de la sandbox. L'échantillon de six fichiers n'est pas cette porte. PNG et HEIC restent refusés, sans sidecar.

### Échantillon proposé, sans chemin

L'inspection a compté, sans noter de noms : JPEG et JPG sans aucune étoile, un seul PNG noté 4, des HEIC notés, aucun sidecar, aucun DNG dans ce premier essai. La personne désigne, avant toute copie :

1. un JPEG ou JPG qui a déjà un paquet XMP et aucune étoile ;
2. un JPEG ou JPG sans paquet XMP ;
3. le PNG qui porte déjà quatre étoiles, et un PNG qui a un paquet XMP sans étoile ;
4. un HEIC noté dont elle sait qu'il a un HDR ou une image auxiliaire ;
5. un HEIC qui a des personnes ou des mots-clés et aucune étoile.

Six fichiers. Pas de DNG. Les originaux ne sont pas copiés tant que ces chemins ne sont pas acceptés. Cette préparation ne les cherche pas.

## Alternatives écartées

- Écrire le sidecar `nom.ext.xmp` quand l'intégré échoue. Écarté : ce serait remplacer l'objectif en silence, et un sidecar existant ne doit pas être réécrit entier.
- Lancer l'écriture à chaque note posée. Écarté : pas de synchronisation dans cette version.
- Considérer des pixels décodés identiques comme une preuve. Écarté par la demande du 2026-12-04.
