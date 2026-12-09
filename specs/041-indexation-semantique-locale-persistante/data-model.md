# Modèle : Index sémantique locale persistante

Données **dérivées** (`ai_`). Aucune table dans `src_*` pour les vecteurs. Le catalogue conserve les photos ; le fichier sémantique conserve les embeddings et l’état d’analyse.

## CatalogInstanceIdentity

Identité stable d’un fichier `catalog.sqlite` ouvert.

| Champ | Contrainte |
|---|---|
| `CatalogInstanceIdentity.value` | UUID v4, créé une fois à la première ouverture post-migration, jamais régénéré pour ce fichier catalogue. |
| Stockage | Table `cull_catalog_meta` ou colonne dédiée (choix implémentation) ; une ligne par fichier catalogue. |

**Non** : le chemin du bundle catalogue, le nom de bibliothèque, ni le chemin d’un dossier photo.

## VectorSpace

Description immuable d’un espace de comparaison.

| Champ | Contrainte |
|---|---|
| `VectorSpace.id` | Chaîne stable, ex. `msiglip-8952a4e-pillow-bicubic-v1-fp16-768`. |
| `modelRevision` | `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6` pour v1. |
| `preprocessRecipe` | `pillow-bicubic-v1`. |
| `tokenizerRevision` | Empreinte du bundle tokenizer Swift figé. |
| `weightPrecision` | `fp16`. |
| `dimension` | 768. |
| `normalization` | L2 → norme 1. |
| `schemaVersion` | Entier du schéma SQLite sémantique. |
| `modelBundleFingerprint` | Hash des fichiers `.mlmodelc` / manifest attendus. |

Deux vecteurs de `VectorSpace` différents ne sont jamais comparés ni servis comme équivalents.

## SemanticIndexFile

Fichier SQLite sur disque (un actif par couple `(catalog_instance_id, ouverture)`).

| Champ | Contrainte |
|---|---|
| `SemanticIndexFile.catalogInstanceId` | UUID, copié à la création ; mismatch → fichier non servi. |
| `SemanticIndexFile.path` | Application Support, hors dossiers photo. |
| `SemanticIndexFile.userVersion` | Migrations GRDB dédiées, indépendantes du catalogue. |

## AnalyzedUnit

Ce qui peut recevoir au plus un vecteur actif par espace.

| Champ | Contrainte |
|---|---|
| `AnalyzedUnit.assetId` | `src_asset.id` > 0 au moment de l’analyse. |
| `AnalyzedUnit.libraryId` | Cohérent avec la photo. |
| `AnalyzedUnit.capturePairRole` | `jpegMember`, `dngAlone`, `ungrouped`, `separatedMember`, `notApplicable`. |
| Règle couple | Couple groupé non séparé : unité = **JPEG** uniquement. |

## SourceFingerprint

| Champ | Contrainte |
|---|---|
| `SourceFingerprint.byteSize` | Octets du fichier au moment de l’encodage. |
| `SourceFingerprint.contentModificationTime` | Date de modification contenu (même sémantique que `Photo` affiché). |
| Limites | Ne détecte pas remplacement iso-taille+mtime ; documenté en spec FR-005. |

## Concordance avant service (lecture)

Un vecteur n’est servi que si **toutes** les conditions suivantes sont vraies :

1. `SemanticIndexFile.catalogInstanceId` = `CatalogInstanceIdentity.value` du catalogue ouvert.
2. Une ligne `src_asset` existe pour `EmbeddingRecord.assetId`.
3. `EmbeddingRecord.libraryId` = `Photo.libraryId`.
4. `EmbeddingRecord.relativePath` = `Photo.relativePath` (NFC, comme le catalogue).
5. `SourceFingerprint` enregistrée = empreinte dérivée de la photo (`byteSize`, `modifiedAt`).
6. `EmbeddingRecord.vectorSpaceId` = espace actif.
7. `EmbeddingRecord.state` = `valid`.

L’entier `asset_id` **seul** ne suffit jamais (restauration, réutilisation d’identifiant, rapprochement slice 008).

**Limite** : même chemin + même taille + même date après remplacement de fichier → pas de détection (documenté, inchangé).

**Couples** : changer `Couple.separated` ne modifie pas `libraryId` / `rel_path` / empreinte du JPEG encodé → le vecteur JPEG reste servi.

## EmbeddingRecord

| Champ | Contrainte |
|---|---|
| `EmbeddingRecord.assetId` | Clé logique — **le fichier encodé**, pas l’entrée groupée. |
| `EmbeddingRecord.vectorSpaceId` | FK `VectorSpace.id`. |
| `EmbeddingRecord.state` | Voir [contracts/etats-analyse.md](contracts/etats-analyse.md). |
| `EmbeddingRecord.vector` | Blob FP16 length = 1536 octets ou NULL si non valide. |
| `EmbeddingRecord.libraryId` | Bibliothèque (`src_root.id`) au moment de l’encodage. |
| `EmbeddingRecord.relativePath` | Chemin relatif NFC enregistré avec le vecteur. |
| `EmbeddingRecord.fingerprint` | `SourceFingerprint` sérialisé. |
| `EmbeddingRecord.encodingSequence` | Compteur monotone par `(asset_id, vector_space_id)` pour rejeter les commits supersédés. |
| `EmbeddingRecord.encodedAt` | Horodatage encodage réussi. |
| `EmbeddingRecord.failureReason` | Texte court si échec / non pris en charge. |
| `EmbeddingRecord.attemptCount` | Pour backoff nouvelle tentative. |

Contrainte unique : `(assetId, vectorSpaceId)` — une ligne active ; vecteurs périmés : `state = stale` ou suppression logique selon contrat stockage.

## IndexingRun

Session de travail (non UI).

| Champ | Contrainte |
|---|---|
| `IndexingRun.id` | UUID. |
| `IndexingRun.startedAt` / `endedAt` | |
| `IndexingRun.cancelRequested` | Bool. |
| `IndexingRun.itemsQueued` / `itemsCompleted` | Compteurs progression. |

## Relations catalogue ↔ sémantique

```mermaid
erDiagram
    CATALOG_INSTANCE ||--o| SEMANTIC_INDEX_FILE : binds
    SEMANTIC_INDEX_FILE ||--o{ EMBEDDING_RECORD : contains
    VECTOR_SPACE ||--o{ EMBEDDING_RECORD : defines
    SRC_ASSET ||--o| EMBEDDING_RECORD : references_by_id
```

`SRC_ASSET` vit dans `catalog.sqlite` ; `EMBEDDING_RECORD` dans le fichier sémantique. Lien validé à la lecture par existence photo + empreinte.

## Transitions d’état (résumé)

| De | Événement | Vers |
|---|---|---|
| — | photo éligible découverte | `pending` |
| `pending` | début encodage | `inProgress` |
| `inProgress` | succès | `valid` |
| `inProgress` | échec récupérable | `failed` |
| `*` | empreinte ou espace change | `stale` |
| `failed` | retry autorisé | `pending` |
| `*` | format / modèle refus | `unsupported` |

Détail : [contracts/etats-analyse.md](contracts/etats-analyse.md).