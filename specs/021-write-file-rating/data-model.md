# Modèle — écriture de la note

Les noms ci-dessous sont ceux que les tâches citent. Ils ne créent pas de table dans cette préparation. La note locale reste celle des slices 018 et 019.

## EtatEcriture

Un fait par photo, distinct de la note locale.

| Champ | Contrainte |
|---|---|
| `EtatEcriture.kind` | `local`, `pending`, `verified` ou `failed`. Pas d'autre valeur. `verified` exige une relecture conforme et des constats de préservation non contredits. |
| `EtatEcriture.failureReason` | Vide sauf si `kind` vaut `failed`. Alors l'une de : `formatRefused`, `externalChange`, `preservation`, `unreadable`, `interrupted`, `access`. |

`local` signifie enregistrée dans Culling, sans écriture demandée ou après une restauration réussie. `pending` signifie demandée et pas encore vérifiée. `failed` couvre le conflit et l'échec ; le texte montré dit lequel.

## ValeurEcrite

| Champ | Contrainte |
|---|---|
| `ValeurEcrite.etoiles` | `nil` pour « Sans note », ou un entier de 1 à 5. Jamais 0, jamais −1. `nil` n'écrit pas un rejet. |

## PreuveFormat

| Champ | Contrainte |
|---|---|
| `PreuveFormat.format` | `jpeg`, `png` ou `heic` pour l'essai. DNG, GIF et WebP n'y entrent pas. |
| `PreuveFormat.acceptee` | Booléen. `false` tant que le compte rendu ne démontre pas la préservation. Un format refusé ne crée pas de sidecar. |

## ConstatPreservation

Cinq constats, chacun `identique`, `modifie` ou `nonVerifie`.

| Champ | Contrainte |
|---|---|
| `ConstatPreservation.note` | La valeur relue par deux lectures distinctes. `verified` est interdit si ce constat n'est pas `identique`. |
| `ConstatPreservation.pixels` | Pixels décodés. Nécessaire, pas suffisant. |
| `ConstatPreservation.contenuCompresse` | Identique, réécrit, ou non comparé. Réécrit ou non comparé laisse `PreuveFormat.acceptee` à faux. Le constat est écrit ; il ne disparaît pas derrière des pixels identiques. |
| `ConstatPreservation.imagesAuxiliaires` | Nombre et présence. `nonVerifie` empêche d'accepter HEIC. |
| `ConstatPreservation.metadonneesEtrangeres` | Mots-clés, personnes, orientation, couleur, HDR, tout champ qui n'est pas la note. Un `modifie` interdit `verified`. |

## SauvegardeEcriture

| Champ | Contrainte |
|---|---|
| `SauvegardeEcriture.emplacement` | Hors du dossier de photos. Dossier temporaire pour l'essai. Conteneur de l'application pour le geste ultérieur. |
| `SauvegardeEcriture.restaurable` | Vrai seulement si les octets d'avant sont encore là et si le fichier actuel est encore celui qui a été écrit. |

La restauration remet ces octets et ramène `EtatEcriture.kind` à `local`. Elle ne change pas la note locale, les décisions, ni les autres photos.

## Persistance, après acceptation seulement

`cull_file_write`, migration `v12-cull-file-write`. L'identifiant `v9-src-root-hidden` reste le dernier au tri alphabétique, comme `v10` et `v11`. Pas de clé étrangère, même règle que `cull_rating`.

| Colonne | Contrainte |
|---|---|
| `asset_id` | clé primaire, le même `src_asset.id` |
| `kind` | `local`, `pending`, `verified`, `failed` |
| `failure_reason` | nul, sauf `failed` |
| `stars` | nul, ou 1 à 5. Nul avec `requested_clear` à 1 : effacement demandé |
| `requested_clear` | 0 ou 1 |
| `backup_name` | nom du fichier de sauvegarde dans le conteneur, ou nul |
| `size`, `mtime_ns`, `content_sha256` | empreinte du fichier après une écriture vérifiée, pour reconnaître un changement ultérieur |
| `updated_at` | instant |

`src_root.write_bookmark`, dans la même migration : BLOB nullable. Le signet de parcours `bookmark` reste celui de la lecture.

La sauvegarde du geste vit dans le conteneur de l'application, sous `write-backups/`, hors de tout `src_root.last_path`.

## Identité après remplacement

`replaceItemAt` produit en général un nouvel identifiant de fichier APFS. La règle R13 de la slice 008, sur une découverte complète, met à part une photo qui a des données quand le numéro de fichier change au même chemin. L'écriture de note ne doit pas laisser la découverte suivante voir ce décalage.

Après un `verified`, une transaction sur le même `src_asset.id` :

- met à jour `size` et `mtime` ;
- réécrit `src_file_obs` avec le nouveau numéro de fichier, la nouvelle taille et la nouvelle date, base `observed` ;
- n'insère aucun départ, ne supprime pas la ligne, ne crée pas une autre photo.

`cull_decision`, `cull_member`, `cull_rating`, `cull_rating_clear` et `cull_collection` ne sont pas réécrits. Les collections manuelles restent des appartenances de cet identifiant. Les collections intelligentes restent des règles : la photo est toujours la même.

Une restauration, automatique ou demandée, fait la même mise à jour d'observation sur le fichier ramené, toujours sans nouveau départ. `kind` revient à `local` seulement pour l'annulation explicite réussie. Un échec de vérification après restauration automatique reste `failed`.

Au relancement, une ligne `pending` est reprise avant toute découverte : octets égaux à la sauvegarde, ou écriture vérifiable et alors conclusion `verified` avec l'observation, ou restauration puis `failed` / `interrupted`.

`ai_technical` n'est pas effacé. `TechnicalAutomaticRules.disposition` compare la taille et la date enregistrées avec celles du fichier. Après la mise à jour de `src_asset`, les nombres précédents ne s'affichent plus ; un calcul ultérieur peut les relire. Les mots-clés et les personnes suivent déjà la même comparaison de taille et de date : ils sont relus, pas supprimés pendant l'écriture. La vignette, indexée par taille et date, se recharge.

Une réécriture atomique faite par une autre application reste sous R13. Seul le geste qui vient d'écrire enregistre la nouvelle observation.

## Règles

- Pas de geste : `kind` reste `local`.
- Demande acceptée et non terminée : `pending`.
- Relecture conforme et constats non contredits : `verified`.
- Refus, changement externe, interruption, accès manquant ou préservation contredite : `failed`, fichier non déclaré modifié. Si le remplacement a déjà eu lieu et la vérification échoue, restauration avant de conclure.
- Un champ Microsoft ou ACDSee absent n'est pas créé. Un champ discordant, ou un `Rating` EXIF présent, donne `failed` avec `failureReason` `preservation` et n'écrit pas.
