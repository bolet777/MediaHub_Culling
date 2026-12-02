# Data Model: Collections manuelles

Le modèle étend le catalogue privé par **une migration** (`v5-cull-member`) qui ajoute **une
table** de la famille `cull_`. Les migrations `v1` à `v4` ne sont pas modifiées. `cull_decision`
et les tables `src_` ne sont jamais écrites par ce code (FR-016, SC-004, SC-008).

Comme `cull_collection` et `cull_decision`, `cull_member` n'est **pas recalculable** : elle contient
des choix de l'utilisateur. Effacer l'index des mots-clés ne la touche pas, et rien ne l'efface
automatiquement.

## `cull_collection` (existante, slice 004) : usage `kind = 'manual'`

| Colonne | Valeur pour une collection manuelle |
|---|---|
| `id` | identifiant jamais réattribué (utilisé comme `collection_id` des membres) |
| `library_id` | bibliothèque propriétaire, **sans clé étrangère** (inchangé) |
| `name`, `name_key` | mêmes règles que la 004 ; **unique par bibliothèque, toutes collections confondues** (index existant, aucun changement) |
| `kind` | `manual` (déjà accepté par le `CHECK` de la 004) |
| `rule_version`, `rule_json` | `NULL` (accepté par le `CHECK`) |
| `created_at` | date de création |

Aucune modification de cette table. **Point de vigilance** : `fetchCollections` / `observeCollections`
de la 004 filtrent déjà `kind = 'smart'` ; la liste des collections intelligentes ne contient donc
jamais de ligne manuelle (V9). `renameCollection` et `deleteCollection` travaillent déjà par
identifiant, quel que soit le type : elles servent aux deux (un test le fige). Une ligne manuelle
relue par `collection(from:)` a la règle `.unrecognized` (pas de `rule_json`) : c'est **`kind`**, jamais
la règle, qui la distingue.

## `cull_member` (nouvelle)

| Colonne | Type | Contrainte | Rôle |
|---|---|---|---|
| `collection_id` | INTEGER | NOT NULL, **clé étrangère** → `cull_collection(id)` `ON DELETE CASCADE` | la collection |
| `asset_id` | INTEGER | NOT NULL, **sans clé étrangère** | la photo (`src_asset.id`), jamais le chemin |
| `added_at` | REAL | NOT NULL | date d'ajout |
| `rel_path` | TEXT | NOT NULL | **copie de contexte** : chemin relatif de la photo à l'ajout. Sert **uniquement** à nommer un membre introuvable. **Jamais lue pour rattacher, comparer ou retrouver une photo** |

Contraintes : `PRIMARY KEY (collection_id, asset_id)` (**pas de doublon par construction**).
Index : `cull_member_asset ON cull_member(asset_id)` (le bloc « Collections » d'une photo cherche par
photo ; la clé primaire sert la recherche par collection).

Pas de `position`, de `library_id` (il se déduit de la collection), de `note`, de `source` ni de
colonne de rapprochement : l'étude (`docs/02-architecture.md`, section 6) prévoit `position` ; il viendra
avec un ordre manuel (constitution IV).

### Pourquoi `asset_id` n'a pas de clé étrangère

C'est la même décision que `cull_decision` (slice 002) : une photo supprimée du catalogue par une
découverte complète **ne doit ni détruire ni bloquer** le choix de l'utilisateur. L'identifiant n'étant
réutilisé pour une nouvelle photo (`AUTOINCREMENT`, prouvé par test), une appartenance orpheline **ne
s'attache à aucune photo créée plus tard** : elle est inerte. Elle ne dit rien des fichiers **remplacés sur
place** : ils gardent leur ligne, donc leur identifiant et leurs appartenances (limite déclarée, I2, I7, I8).
C'est le comportement demandé (FR-017, FR-018).

### Pourquoi `collection_id` a une clé étrangère en cascade

Supprimer une collection supprime **exactement** ses appartenances (FR-015), dans la même transaction,
sans code à oublier. `Catalog.init` active `foreignKeysEnabled` (test de caractérisation T003).

### Garde à l'écriture (une seule transaction)

Ajouter un membre exige, dans la **même** transaction que l'écriture :

1. la collection existe et `kind = 'manual'` ;
2. la photo existe dans `src_asset` ;
3. `src_asset.root_id == cull_collection.library_id` (FR-008).

Sinon : erreur typée, rien n'est écrit. L'écriture est `INSERT OR IGNORE` : une photo déjà membre ne change
**ni la date ni le chemin copié** et ne provoque pas d'erreur (US2, scénario 5).

## Ce que la slice lit

| Besoin | Source | Remarque |
|---|---|---|
| Photos d'une collection | `cull_member` ⨝ `src_asset` (`root_id = library_id`), ordre de la bibliothèque (`rel_path` casse ignorée) | **une seule requête** pour la grille et le nombre (FR-009, FR-011, SC-005) |
| Nombre d'une collection | `COUNT` de cette requête | exact, jamais provisoire (aucune lecture de fichier) |
| Membres introuvables | membres dont `asset_id` n'est plus dans `src_asset` de la bibliothèque | nombre et chemins copiés (`rel_path`) ; jamais supprimés d'office |
| Collections d'une photo | `cull_member` ⨝ `cull_collection` par `asset_id` | bloc « Collections » ; seulement les `manual` de la bibliothèque affichée |
| Collections proposées à l'ajout | `cull_collection` `kind = 'manual'` de la bibliothèque | triées par nom |

## Invariants et leur vérification

| Invariant | Vérifié par |
|---|---|
| V1 : le couple (collection, photo) est unique, même par deux appels ou deux fils | clé primaire ; test : deux ajouts, un seul membre, date et chemin d'origine conservés ; ajouts concurrents |
| V2 : une photo peut être dans plusieurs collections | test : trois collections, trois membres, une photo |
| V3 : ajouter, retirer, créer, renommer, supprimer, oublier n'écrit ni `cull_decision`, ni `src_*` | test d'octets : lignes avant et après |
| V4 : seule la table `cull_member` est ajoutée, `v1` à `v4` intactes | test de schéma (liste des tables, SQL des tables existantes) ; `RelaunchTests` mis à jour |
| V5 : supprimer une collection supprime ses membres et ceux-là seuls | test : membres d'une autre collection intacts ; photos et décisions identiques |
| V6 : une collection ne contient que des photos de sa bibliothèque | test : ajout d'une photo d'une autre bibliothèque refusé, rien écrit |
| V7 : un identifiant supprimé n'est jamais réutilisé ; un membre n'est jamais rattaché à un fichier créé plus tard | test : photo supprimée (`removePhotos`), fichier recréé au même chemin (`upsertPhotos`) : nouvel `asset_id`, absent des collections, ancien membre introuvable |
| V8 : une photo réécrite en place reste membre | test : `upsertPhotos` avec taille ou date différentes : même `asset_id`, toujours membre |
| V9 : les collections manuelles n'apparaissent pas dans les collections intelligentes, et inversement ; les intelligentes n'ont jamais de membre | test de catalogue ; ajout à une intelligente refusé |
| V10 : le nombre est celui de la grille | test : nombre == `photoIDs(inCollection:).count` après chaque opération |
| V11 : une bibliothèque `missing` ou `inaccessible` ne rend aucun membre introuvable | test : photos `unavailable` conservées, membres comptés |
| V12 : un membre introuvable n'est compté ni affiché mais reste enregistré, avec son ancien chemin | test : nombre, liste des introuvables, `rel_path` copié |
| V13 : « oublier » supprime exactement les introuvables de la collection | test : membres présents et autres collections intacts |
| V14 : les collections ne sont jamais listées pour une autre bibliothèque | test de catalogue |
| V15 : une collection manuelle n'est pas affectée par l'effacement ou la reconstruction de l'index des mots-clés | test : effacer l'index, collections et membres intacts |
| V16 : échec d'écriture : rien à moitié fait (créer-et-ajouter atomique) | test : déclencheur SQLite réversible sur `cull_member` : aucune collection vide laissée |

## Ce qui n'est pas dans le modèle

Ordre manuel (`position`), collections imbriquées, portée multi-bibliothèques, rapprochement des
déplacements et renommages, empreintes, historique des ajouts, notes, couleurs, icônes, sélection
multiple.
