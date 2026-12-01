# Data Model: Parcourir une bibliothèque

Sous-ensemble de `docs/02-architecture.md`, section 6. Seules les tables
écrites par cette slice existent. Les noms d'entités suivent la spec ;
les codes entre parenthèses sont les valeurs stockées.

Identité d'une bibliothèque : chemin résolu du dossier, forme Unicode NFC.
Un second ajout du même chemin met à jour la ligne existante.

Les noms visibles de la spec correspondent aux codes stockés :

| Spec | Code |
|---|---|
| en ligne | `online` |
| absente | `missing` |
| inaccessible | `inaccessible` |
| présente | `present` |
| illisible | `unreadable` |
| indisponible | `unavailable` |

## Bibliothèque (`src_root`)

| Field | Constraints | Notes |
|---|---|---|
| `Bibliotheque.id` | Required, stable, unique | Identifiant interne |
| `Bibliotheque.kind` | Required, enum `folder` | Seule valeur produite. `mediahub` n'est pas écrit |
| `Bibliotheque.name` | Required, non-empty | Nom du dossier, affiché dans la barre latérale |
| `Bibliotheque.bookmark` | Required, non-empty data | Signet de sécurité accordé par le choix du dossier |
| `Bibliotheque.volumeUUID` | Optional | Manquant si le volume n'en expose pas |
| `Bibliotheque.lastPath` | Required, non-empty, unique | Dernier chemin résolu, forme NFC. Un même chemin met à jour la ligne |
| `Bibliotheque.state` | Required, enum `online`, `missing`, `inaccessible` | `online` : lisible. `missing` : volume ou chemin introuvable. `inaccessible` : trouvé, lecture refusée |

Relations : une bibliothèque possède zéro ou plusieurs photos.

Transitions :

- Ajout réussi → `online`.
- Résolution du signet impossible, ou chemin disparu → `missing`. Les photos restent.
- Signet résolu mais lecture du dossier refusée → `inaccessible`. Les photos restent.
- Dossier de nouveau lisible → `online`, puis la découverte réconcilie les photos.

## Photo (`src_asset`)

| Field | Constraints | Notes |
|---|---|---|
| `Photo.id` | Required, stable, unique | Identifiant interne |
| `Photo.libraryId` | Required, references `Bibliotheque.id` | |
| `Photo.relativePath` | Required, non-empty, no leading slash, unique within `Photo.libraryId` | Chemin relatif NFC |
| `Photo.fileExtension` | Required, lowercase, enum `jpg`, `jpeg`, `heic`, `heif`, `png`, `tif`, `tiff`, `gif`, `webp` | Refusée à la découverte si hors liste |
| `Photo.byteSize` | Required, integer, greater than or equal to 0 | |
| `Photo.modifiedAt` | Required | Date de modification lue, jamais écrite |
| `Photo.state` | Required, enum `present`, `unreadable`, `unavailable` | |

Relations : une photo appartient à une bibliothèque.

Transitions :

- Fichier accepté et vignette possible → `present`.
- Extension acceptée, ImageIO sans image → `unreadable`.
- Bibliothèque `missing` ou `inaccessible` → ses photos deviennent `unavailable`.
- Bibliothèque `online` et fichier absent → la ligne est supprimée.
- Bibliothèque `online` et fichier de nouveau lisible → `present` ou `unreadable` selon le décodage.

La sélection courante n'est pas une entité persistée.

## Validation

- Aucune ligne n'est écrite dans le dossier de photos.
- `Photo.fileExtension` hors liste ne peut pas être insérée.
- Deux photos d'une même bibliothèque ne partagent pas `Photo.relativePath`.
- Passer une bibliothèque à `missing` ou `inaccessible` ne supprime pas ses photos.
