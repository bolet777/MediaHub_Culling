# Data Model: Mots-clés des photos et filtre par mot-clé

Le modèle étend le catalogue privé des slices 001 et 002 (`src_root`,
`src_asset`, `cull_decision`) par **une migration** (`v3-src-keywords`) qui
ajoute quatre tables de la famille `src_`. Tout ce qui suit est **dérivé des
fichiers et recalculable** : effacer ces tables puis actualiser redonne le même
contenu (FR-029). Aucune table `cull_` n'est ajoutée ni modifiée (SC-010).

Les clés étrangères sont actives (`foreignKeysEnabled`). Les quatre tables
référencent `src_asset(id) ON DELETE CASCADE` : quand la découverte retire une
photo, ses mots-clés partent avec elle. `cull_decision` n'a **pas** de clé
étrangère et n'est jamais touchée.

## Lecture d'une photo (`src_meta`)

Une ligne par photo lue. Absence de ligne = « lecture à venir ».

| Colonne | Type | Contrainte | Rôle |
|---|---|---|---|
| `asset_id` | INTEGER | PK, → `src_asset(id)` CASCADE | la photo |
| `image_size` | INTEGER | NOT NULL ≥ 0 | taille du fichier **au moment de la lecture** |
| `image_mtime` | REAL | NOT NULL | date de modification **au moment de la lecture** |
| `image_status` | TEXT | `read` \| `unsupported` \| `unreadable` | métadonnées intégrées lues, format non pris en charge (GIF, WebP), ou image illisible |
| `source` | TEXT | `image` \| `sidecar` \| `both` \| `none` | sources qui portent au moins un mot-clé de la photo (FR-014, réunion) |
| `anomalies` | INTEGER | NOT NULL ≥ 0 | entrées ignorées (composante vide, valeur vide) |
| `iptc_unread` | INTEGER | NOT NULL DEFAULT 0, 0 \| 1 | l'image porte un XMP **et** un bloc IPTC, dont les mots-clés ne sont pas lus : lecture potentiellement incomplète. Toujours 0 pour une image `unreadable` ou `unsupported` |
| `read_at` | REAL | NOT NULL | date de la lecture |

`image_size` et `image_mtime` sont **distincts** de `src_asset.size` et `.mtime`,
que la découverte réécrit à chaque passage : la comparaison pour décider d'une
relecture se fait contre ces valeurs-ci.

**Cas d'une photo « non lue »** : `image_status = unreadable` ou `unsupported`
sans sidecar lisible. `source = none` et aucune ligne `src_tag` : le bloc dit
« Mots-clés non lus », jamais « Aucun mot-clé » (FR-009).
**Cas d'une photo « lue sans mot-clé »** : `image_status = read`, `source = none`,
aucune ligne `src_tag`.

## Sidecar rattaché (`src_sidecar`)

| Colonne | Type | Contrainte | Rôle |
|---|---|---|---|
| `asset_id` | INTEGER | → `src_asset(id)` CASCADE | la photo candidate |
| `rel_path` | TEXT | NOT NULL, relatif, NFC | chemin du sidecar dans la bibliothèque |
| `naming` | TEXT | `full` \| `basename` | `nom.ext.xmp` ou `nom.xmp` |
| `size` | INTEGER | NOT NULL ≥ 0 | taille au moment de la lecture |
| `mtime` | REAL | NOT NULL | date au moment de la lecture |
| `state` | TEXT | `ok` \| `unreadable` \| `ambiguous` \| `superseded` | voir ci-dessous |

Clé primaire (`asset_id`, `rel_path`).

| État | Signification | Ses mots-clés |
|---|---|---|
| `ok` | rattaché, bien formé, retenu | lus |
| `unreadable` | rattaché mais mal formé, tronqué, vide ou illisible | **jamais retenus** |
| `ambiguous` | `nom.xmp` alors que plusieurs photos du dossier portent ce nom de base : une ligne par photo candidate | non lus |
| `superseded` | une autre sidecar de la même photo est plus récente | non lus |

Un sidecar sans photo n'a aucune ligne. Le suivi d'un sidecar porte sur sa
présence, son nom, sa taille et sa date : tout écart avec la ligne enregistrée
déclenche la relecture de la photo.

## Mot-clé brut (`src_keyword`)

Chaque valeur **telle qu'elle a été lue**, champ par champ : de quoi refaire la
consolidation sans relire les fichiers, et dire d'où vient chaque mot-clé
(FR-005).

| Colonne | Type | Contrainte | Rôle |
|---|---|---|---|
| `asset_id` | INTEGER | → `src_asset(id)` CASCADE | la photo |
| `container` | TEXT | `image` \| `sidecar` | origine du fichier |
| `field` | TEXT | `dc:subject` \| `lr:hierarchicalSubject` \| `digiKam:TagsList` \| `MicrosoftPhoto:LastKeywordXMP` \| `iptc:Keywords` | champ d'origine |
| `ord` | INTEGER | NOT NULL ≥ 0 | rang dans le champ |
| `raw_value` | TEXT | NOT NULL | valeur lue, non normalisée |

Clé primaire (`asset_id`, `container`, `field`, `ord`). Les valeurs vides et
celles qui ne contiennent que des espaces ne sont pas écrites (comptées dans
`anomalies`). Toute valeur est lue de façon **identique** quelle que soit la
forme Unicode du fichier : la normalisation se fait au calcul de `src_tag`.

## Mot-clé consolidé (`src_tag`)

Les **chemins** de la photo, ancêtres compris, **réunion** de l'image et du
sidecar retenu. Une photo sans mot-clé n'a aucune ligne.

| Colonne | Type | Contrainte | Rôle |
|---|---|---|---|
| `asset_id` | INTEGER | → `src_asset(id)` CASCADE | la photo |
| `path_key` | TEXT | NOT NULL | clé de comparaison : composantes normalisées (NFC, casse, espaces) jointes par U+001F |
| `display_path` | TEXT | NOT NULL | chemin tel que le fichier l'écrit, composantes jointes par U+001F |
| `depth` | INTEGER | NOT NULL ≥ 1 | nombre de composantes |
| `assigned` | INTEGER | 0 ou 1 | 1 : chemin lu dans un champ ; 0 : ancêtre d'un chemin lu |
| `in_image` | INTEGER | 0 ou 1 | l'image porte ce chemin (ou, pour un ancêtre, l'un de ses descendants) |
| `in_sidecar` | INTEGER | 0 ou 1 | le sidecar retenu le porte (idem) |

`in_image + in_sidecar ≥ 1`. Clé primaire (`asset_id`, `path_key`). Index sur (`path_key`, `asset_id`).

Un chemin lu dans les deux sources n'a **qu'une ligne** (`in_image = 1`, `in_sidecar = 1`) : c'est la réunion, sans perdre la provenance. Un mot-clé plat absorbé par un chemin (contrat de lecture, section 6) ajoute sa source à la ligne du chemin ; le détail champ par champ reste dans `src_keyword`.

Une ligne `assigned = 0` existe pour chaque préfixe strict d'un chemin retenu
(`Lieux` pour `Lieux › Architecture`). Si ce préfixe est aussi un chemin lu, la
ligne est `assigned = 1`. C'est ce qui rend le filtre « descendants compris »
une simple égalité sur `path_key` (`research.md`, section 6).

Aucune table ne porte le séparateur U+001F dans une composante : les caractères
de contrôle sont retirés à la lecture.

## Requêtes de référence (contrat du catalogue)

| Besoin | Forme |
|---|---|
| Mots-clés effectifs d'une photo | lignes `src_tag` de la photo, plus état de lecture (`src_meta`) et sidecars (`src_sidecar`) |
| Provenance détaillée d'un mot-clé (champs) | lignes `src_keyword` de la photo, consolidées en mémoire par la même fonction pure |
| Liste des mots-clés de la bibliothèque | `src_tag` ⨝ `src_asset` filtré par `root_id`, groupé par `path_key` : nombre de photos distinctes, orthographe la plus fréquente de `display_path` |
| Photos d'un filtre | `src_tag` ⨝ `src_asset` où `root_id = ?` et `path_key = ?` |
| Photos à lire | photos de la bibliothèque sans ligne `src_meta`, ou dont la taille ou la date de l'image diffèrent de `src_meta`, ou dont le sidecar diffère de `src_sidecar` |
| Progression | nombre de photos à lire au départ, et lues |

## Règles de validation

- **V1** : une photo a au plus une ligne `src_meta`, au plus un chemin par `path_key` dans `src_tag`.
- **V2** : `src_meta.source` est `image` si toutes les lignes `src_tag` de la photo ont `in_sidecar = 0`, `sidecar` si toutes ont `in_image = 0`, `both` sinon.
- **V3** : `src_meta.source = none` ⇒ aucune ligne `src_tag`.
- **V4** : un sidecar `unreadable`, `ambiguous` ou `superseded` n'a aucune ligne `src_keyword` ; et une image `unreadable` ou `unsupported` n'en a aucune non plus.
- **V5** : l'écriture d'une photo (ses lignes `src_meta`, `src_sidecar`, `src_keyword`, `src_tag`) est **une transaction** : une photo n'est jamais à moitié lue.
- **V6** : aucune écriture de ces tables ne touche `src_asset` ni `cull_decision`.
- **V8** : `src_meta.iptc_unread = 1` ⇒ `image_status = read`. Aucune ligne `src_keyword` n'est écrite pour l'IPTC non lu ; `iptc_unread` ne change ni `source`, ni `src_tag`.
- **V7** : `src_meta` conserve `image_size`/`image_mtime` de **la lecture** même si `src_asset` a été réécrite depuis.

## Transitions

| Événement | `src_meta` | `src_sidecar` | `src_keyword`, `src_tag` |
|---|---|---|---|
| Première lecture | créée | créée si sidecar | créées |
| Image modifiée (taille ou date) | mise à jour | recomparée | remplacées |
| Sidecar ajouté, modifié, supprimé | `source` recalculée | ligne créée, mise à jour ou supprimée | remplacées |
| Image illisible | `unreadable` | inchangée | lignes `image` supprimées, `src_tag` recalculée (sidecar seul) |
| Photo retirée par la découverte | supprimée (CASCADE) | supprimée | supprimées |
| Reconstruction de l'index (effacer puis actualiser) | recréée | recréée | recréées, mêmes valeurs |
| Image remplacée (XMP/IPTC différents) | `iptc_unread` recalculé | inchangée | remplacées |
| Découverte sans changement de fichier | inchangée | inchangée | inchangées (pas de relecture) |

## Données hors catalogue

Aucun fichier n'est ajouté dans les dossiers de photos, aucun cache de mots-clés
n'est écrit hors du catalogue. Le filtre actif et le texte de recherche de la
liste vivent en mémoire de l'application (FR-019) ; aucune préférence nouvelle.

## Ce que ce modèle prépare, sans le construire

`cull_tag` (tags ajoutés dans Culling), `dk_*` (catalogue digiKam) et `ai_tag`
(IA) auront leurs propres tables. `src_tag` ne reçoit jamais leurs valeurs
(`docs/02-architecture.md`, section 6, « quatre origines, jamais mélangées »).
Une colonne `written_by` (marqueur de Facet) pourra s'ajouter à `src_keyword`
sans toucher au reste.
