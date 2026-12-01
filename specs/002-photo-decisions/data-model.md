# Data Model: Décisions sur les photos

Sous-ensemble de `docs/02-architecture.md`, section 6, famille `cull_`. Cette
slice ajoute une seule table, `cull_decision`, par une migration qui suit celle
de la slice 001 (`specs/001-browse-library/data-model.md`). `src_root` et
`src_asset` ne sont pas modifiées.

Les noms visibles de la spec correspondent aux codes stockés :

| Spec | Code | Stocké |
|---|---|---|
| Conserver | `keep` | oui |
| À revoir | `maybe` | oui |
| Rejeter | `reject` | oui |
| Sans décision | (aucune ligne) | non : absence de ligne |

## Décision (`cull_decision`)

| Field | Constraints | Notes |
|---|---|---|
| `Decision.photoId` | Required, unique, primary key. Identifie `Photo.id`, sans clé étrangère | Colonne `asset_id`. Une seule décision active par photo. Pas de `CASCADE` : une suppression de photo ne détruit pas la décision (`research.md`, section 4) |
| `Decision.value` | Required, enum `keep`, `maybe`, `reject` | Colonne `flag`. `NULL` interdit. « Sans décision » n'est jamais écrit |
| `Decision.updatedAt` | Required, secondes depuis 1970 | Colonne `updated_at`. Date du dernier changement, écrite par l'application |
| `Decision.libraryId` | Required, positif | Colonne `lib_id`. Copie de `Photo.libraryId` au moment de la décision. Contexte de récupération, jamais lu par cette slice (voir « Rôle de `lib_id` et `rel_path` ») |
| `Decision.relativePath` | Required, non-empty, sans barre oblique initiale | Colonne `rel_path`. Copie de `Photo.relativePath` au moment de la décision. Contexte de récupération, jamais lu par cette slice (voir « Rôle de `lib_id` et `rel_path` ») |

Relations : une photo a zéro ou une décision. Une décision désigne une photo
qui existe au moment de l'écriture ; elle peut survivre à cette photo.

Transitions, pour une photo existante (lignes : action ; colonnes : état avant) :

| Action \ état avant | Sans décision | Conserver | À revoir | Rejeter |
|---|---|---|---|---|
| Conserver | → Conserver | inchangé | → Conserver | → Conserver |
| À revoir | → À revoir | → À revoir | inchangé | → À revoir |
| Rejeter | → Rejeter | → Rejeter | → Rejeter | inchangé |
| Sans décision | inchangé | → Sans décision (ligne supprimée) | → Sans décision | → Sans décision |

- « Inchangé » ne réécrit ni la valeur ni `Decision.updatedAt`.
- Toute autre transition remplace la valeur de la ligne et met à jour `Decision.updatedAt`, sans jamais produire deux lignes pour une photo.
- Une action sur une photo qui n'existe plus dans `src_asset` n'écrit aucune ligne.

Lecture : les décisions affichées pour une bibliothèque sont celles dont
`Decision.photoId` désigne une photo de cette bibliothèque dans `src_asset`.
Une décision dont la photo a disparu de `src_asset` n'est ni lue ni affichée
(limite d'identité, `research.md`, section 4).

## Rôle de `lib_id` et `rel_path` (validé à la revue du 2026-12-01)

Ces deux colonnes sont un **contexte de récupération**, rien de plus.

- **Ce qu'elles sont** : une copie, faite dans la même transaction que
  l'écriture de la décision, de la bibliothèque et du chemin relatif de la
  photo que `Decision.photoId` désigne à cet instant. Elles servent à savoir,
  plus tard, de quel fichier venait une décision devenue orpheline, et
  fourniront un point de départ à une future slice de rapprochement.
- **Cohérence avec la photo référencée** : à chaque écriture,
  `Decision.libraryId = Photo.libraryId` et
  `Decision.relativePath = Photo.relativePath` pour la photo `Decision.photoId`.
  Comme un identifiant de photo garde son chemin toute sa vie
  (`upsertPhotos` s'appuie sur le chemin), la copie reste vraie tant que la
  photo existe. Elle n'est recopiée que quand l'état de la décision change.
  Une décision orpheline garde la valeur qu'avait la photo au dernier
  changement : c'est son seul témoin.
- **Ce qu'elles ne sont pas** : une identité durable. L'identité d'une décision
  reste `Decision.photoId`. L'application ne lit, ne compare ni ne requête
  jamais ces colonnes. Aucune requête ne retrouve une photo « au même chemin »
  pour lui donner une décision, et aucune relecture, aucun ajout de dossier ni
  aucun relancement ne déclenche de rapprochement automatique. Un nouveau
  fichier au même chemin qu'une photo disparue est une nouvelle photo, sans
  décision (`research.md`, section 4).
- **Ce qui les remplacera** : une identité durable (empreinte d'image, file
  « À rapprocher », rapprochement explicite). Elle est un chantier distinct,
  suivi dans [`specs/README.md`](../README.md), « Suivi des chantiers ». Elle
  décidera alors si ces colonnes servent de point de départ, sont
  complétées ou sont retirées.
- **Vérifié par** : `DecisionTests` (copie cohérente à chaque écriture, ligne
  orpheline qui ne s'attache pas à un fichier de même chemin, aucune lecture de
  ces colonnes) et `DecisionDiscoveryTests` (disparition puis nouveau fichier au
  même chemin, avec la vraie découverte, sur dossier temporaire).

## Validation

- `Decision.value` hors de `keep`, `maybe`, `reject` est refusé par le catalogue.
- Une seconde écriture pour la même photo met à jour la ligne ; elle n'en crée pas une deuxième.
- Aucune table autre que `cull_decision` n'est créée. Aucun champ de `src_root` ni de `src_asset` n'est modifié, ni aucune ligne par une écriture de décision.
- Une découverte, un `upsertPhotos`, un `removePhotos` ou un relancement ne modifient aucune ligne de `cull_decision`.
- Une décision n'est écrite ni dans un dossier de photos, ni dans un sidecar.
- Un identifiant de photo supprimée n'est jamais réattribué (`src_asset.id` est `AUTOINCREMENT`) : une décision orpheline ne peut pas s'attacher à une autre photo.
- Une photo remplacée **sur place** (même chemin, le fichier n'a jamais disparu entre deux découvertes) garde son identifiant et donc sa décision, même si son contenu est tout autre. L'identité actuelle est un chemin, pas un contenu : limite connue, voir `research.md`, section 4.

## Données hors catalogue

La préférence « Passer à la photo suivante après une décision » n'est pas une
donnée de tri. Elle est mémorisée dans les préférences de l'application, pas
dans `cull_decision` (`research.md`, section 7).
