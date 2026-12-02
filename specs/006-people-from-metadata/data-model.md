# Data Model: Personnes issues des métadonnées

Le modèle étend le catalogue privé par **une migration** (`v6-src-person`) qui ajoute **deux tables** de la
famille `src_`. Les migrations `v1` à `v5` ne sont **pas modifiées**. Les deux tables sont **recalculables** :
elles ne contiennent **aucun choix de l'utilisateur** (contrairement à `cull_decision`, `cull_collection` et
`cull_member`). Les écrire ou les effacer ne touche **jamais** `cull_*`, `src_asset`, `src_meta`, `src_sidecar`,
`src_keyword` ni `src_tag` (FR-016).

Comme pour les mots-clés (003), l'unité d'écriture est **la photo** : `src_person` et `src_person_read` sont
remplacées **ensemble, avec les tables de mots-clés, en une transaction** (`Catalog.writeKeywordRead`, FR-017).

## `src_person_read` (nouvelle) : l'état de lecture des personnes d'une photo

| Colonne | Type | Contrainte | Sens |
|---|---|---|---|
| `asset_id` | INTEGER | PK, `REFERENCES src_asset(id) ON DELETE CASCADE` | la photo |
| `unnamed_faces` | INTEGER | `NOT NULL`, `>= 0` | zones de **visage** sans nom retenu (nom absent, vide ou invalide) ; **toujours 0 quand la lecture est limitée** (`regions_not_interpreted` ou `mwg_names_unsupported`) : le nom manque peut-être à cause de la limite |
| `invalid_regions` | INTEGER | `NOT NULL`, `>= 0` | zones nommées dont la géométrie est invalide (le nom est conservé) |
| `regions_not_interpreted` | INTEGER | `NOT NULL`, `IN (0, 1)` | 1 : le paquet contient l'élément des régions (par URI) mais **aucune région exploitable** n'en est sortie |
| `mwg_names_unsupported` | INTEGER | `NOT NULL`, `IN (0, 1)` | 1 : image HEIC ou HEIF dont les régions MWG sont présentes mais dont ImageIO ne rend pas le nom : les noms MWG de cette photo ne sont **pas pris en charge** (`research.md`, 3.3). Les noms lus ailleurs sont conservés |
| `read_at` | REAL | `NOT NULL` | instant où la lecture a **commencé** (même valeur que `src_meta.read_at` de la même écriture) |

**Une ligne existe ⇔ la photo a été lue pour ses personnes.** Son absence = « pas encore lue » (FR-007) et
rend la photo « à lire » (`research.md`, section 7). L'état affiché (`withPeople`, `noPerson`, `unread`) est
**calculé**, jamais stocké : par `PhotoPeopleInfo.resolve` à partir de cette ligne, de `src_person`, de
`src_meta.image_status` et de `src_sidecar.state` (déjà là, même lecture).

Pourquoi **pas** de colonnes sur `src_meta` : cela modifierait une table de la 003 (`v1` à `v5` identiques
est un invariant testé depuis la 005). Pourquoi **pas** d'état stocké : il se déduit sans risque de
désaccord avec les lignes.

## `src_person` (nouvelle) : un nom lu, avec sa provenance

| Colonne | Type | Contrainte | Sens |
|---|---|---|---|
| `asset_id` | INTEGER | `NOT NULL`, `REFERENCES src_asset(id) ON DELETE CASCADE` | la photo |
| `container` | TEXT | `IN ('image', 'sidecar')` | d'où vient le nom |
| `schema` | TEXT | `IN ('mwg', 'mp', 'iptc')` | structure lue : régions MWG, régions Microsoft, `PersonInImage` |
| `ord` | INTEGER | `>= 0` | rang dans la liste de ce conteneur et de ce schéma (ordre du fichier) |
| `name_key` | TEXT | `NOT NULL`, `length > 0` | **forme de comparaison** (NFC, minuscules, accents conservés) : ce qui réunit les photos |
| `display_name` | TEXT | `NOT NULL`, `length > 0` | nom nettoyé, **orthographe du fichier** |
| `region` | TEXT | `IN ('valid', 'invalid', 'none')` | `valid` : zone lisible ; `invalid` : zone présente, géométrie invalide ; `none` : nom seul |

Clé primaire `(asset_id, container, schema, ord)`. Index `src_person_by_key (name_key, asset_id)` : le nombre
et la grille d'une personne passent par lui.

Contrainte de cohérence (`CHECK`) : `schema = 'iptc'` ⇒ `region = 'none'` (un nom de `PersonInImage` n'a pas de zone).

**Ce qui n'est pas stocké** : les zones de visage **sans nom** (seulement leur nombre, `unnamed_faces`) ;
les régions d'animal et autres types ; le type de la région (`Face` seul est retenu) ; le contenu brut du
paquet XMP ; **toute géométrie** (x, y, largeur, hauteur, repère, dimensions de référence).

### Pourquoi la géométrie n'est pas stockée

Décision de l'utilisateur du 2026-12-02 : **rien d'inutilisé n'est persisté**. Aucune colonne `anchor`, `x`, `y`,
`w`, `h`, `applied_w`, `applied_h`. La géométrie est lue pour décider « valide ou invalide », puis oubliée ;
le jour où une slice dessinera les zones, elle relira les fichiers. `testNoGeometryColumnIsStored` vérifie la
liste exacte des colonnes des deux tables.

### Pourquoi `display_name` en plus de `name_key`

L'orthographe affichée est **celle de la plupart des fichiers** (égalité : ordre alphabétique) ; elle se
décide **à la lecture** de la liste (`LibraryPerson`), pas à l'écriture : elle change si les photos changent.

## Ce que la slice lit

| Besoin | Lecture |
|---|---|
| Section « PERSONNES » | `name_key`, orthographe la plus fréquente, `COUNT(DISTINCT asset_id)` des photos de la bibliothèque (jointure `src_asset.root_id`), tri nombre décroissant puis nom |
| Vue d'une personne | `asset_id` des photos de la bibliothèque dont une ligne porte ce `name_key`, **dans l'ordre de la bibliothèque** (la grille ré-ordonne) ; **même requête** que le nombre |
| Bloc de la photo | lignes de la photo, `src_person_read`, `src_meta.image_status`, `src_sidecar` |
| Limites de bibliothèque | `PeopleReadLimits` : photos `unread` pour une **vraie** raison (image ou sidecar illisible), et, à part, photos à lecture **potentiellement incomplète** (`regions_not_interpreted` ou `mwg_names_unsupported`) |
| Photos à lire | photos sans ligne `src_person_read` (condition **ajoutée** à `photosNeedingKeywordRead`) |

Les lectures passent par des **observations** (comme `observeKeywords`) : une seule pour la section, une pour
la vue active, une pour le bloc de la photo ; elles ne publient que si leur résultat change.

## Invariants et leur vérification

| # | Invariant | Vérifié par |
|---|---|---|
| D1 | La migration `v6` ajoute **exactement** deux tables (`src_person`, `src_person_read`) et un index ; le SQL de `v1` à `v5` est **identique** ; elle est idempotente | `PeopleCatalogTests`, `RelaunchTests` |
| D2 | Une ligne `src_person_read` existe ⇔ une ligne `src_meta` existe pour la photo, après toute écriture | `PeopleCatalogTests` |
| D3 | Toute ligne `src_person` a sa photo dans `src_person_read` | `PeopleCatalogTests` |
| D4 | Supprimer une photo (découverte) supprime ses lignes par cascade ; la décision reste (002) | `PeopleCatalogTests` |
| D5 | `writeKeywordRead` écrit mots-clés **et** personnes en **une transaction** : un échec simulé (déclencheur SQLite) ne laisse ni l'un sans l'autre ni une photo à moitié | `PeopleCatalogTests` |
| D6 | Une lecture plus ancienne n'écrase pas une plus récente (`stale`) pour les personnes aussi | `PeopleCatalogTests` |
| D7 | Une photo sans ligne `src_person_read` est « à lire », puis ne l'est plus ; une photo inchangée n'est pas relue | `PeopleCatalogTests`, `PeopleIndexerTests` |
| D8 | `clearKeywordIndex` efface les deux tables ; photos, décisions, collections, appartenances intactes | `PeopleCatalogTests` |
| D9 | Une même photo compte **une fois** par `name_key` (deux schémas, deux sources, deux zones) | `PeopleCatalogTests` |
| D10 | Aucune écriture dans `cull_decision`, `cull_collection`, `cull_member`, `src_asset` ni les tables de mots-clés (octets) | `PeopleCatalogTests`, `PeopleModelTests` |
| D11 | Un `CHECK` refuse un nom vide et une zone sur un nom de `PersonInImage` ; **aucune colonne de géométrie n'existe** | `PeopleCatalogTests` |
| D12 | Le nombre d'une personne == le nombre d'identifiants de sa vue, pour chaque personne des fixtures | `PeopleCatalogTests`, `PeopleGridTests` |

## Ce qui n'est pas dans le modèle

Pas de table `person` (une personne n'est pas une entité stockée : une forme de comparaison dans une
bibliothèque) ; pas d'identifiant de personne ; pas de fusion, d'alias, de photo-portrait ; pas de lien avec
`cull_collection` ; pas de rattachement au catalogue digiKam (`dk_`) ; pas de contenu brut du paquet XMP ;
pas de copie du nom dans `src_keyword` ni `src_tag` (un nom lu comme personne **n'est pas** un mot-clé).
