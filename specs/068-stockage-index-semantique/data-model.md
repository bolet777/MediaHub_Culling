# Data model — slice 068

Aucun changement de données. Schéma `ai_meta`, `ai_vector_space`, `ai_embedding` et migrations `ai-v1` à `ai-v5` identiques.

## Unités internes

| Unité | Fichier | Rôle | Entrées |
|---|---|---|---|
| `SemanticIndexSchema` (enum) | `SemanticIndexSchema.swift` | `migrator`, `databaseConfiguration()`, `openDatabasePool(path:configuration:)` (crochet `SemanticIndex.testingDatabasePoolOpener`), `assertCatalogInstanceID(_:in:)`, `readStoredCatalogInstanceID(at:)` | chemin, `Database` |
| `SemanticIndexStore` (enum) | `SemanticIndexStore.swift` | instructions SQL : ligne, upsert, conversions, espace, époque, états (`pending`, `stale`, reprise, invalidation), comptes, pages | `Database` |
| `SemanticIndexLifecycle` (enum) | `SemanticIndexLifecycle.swift` | `open`, `create`, `openOrCreate`, variantes « admission tenue », `erase`, `quarantine`, `refusalReason(forOpenError:)`, suppression et déplacement des fichiers | catalogue, URL, espace actif |
| `SemanticIndex` (classe publique) | `SemanticIndex.swift` | types publics, handle, fermeture unique, façade statique | — |
| | `SemanticIndex+Storage.swift` | opérations (transactions → `SemanticIndexStore`) | — |
| | `SemanticIndex+Encoding.swift` | protocole de commit (transactions, décisions → `SemanticIndexStore`) | — |

## Coordination (ajouts internes)

| Élément | Rôle |
|---|---|
| `SemanticIndexPathCoordination.awaitInitialFileBootstrap(databaseURL:)` | attend la fin d'une création initiale en cours ; `fileMutationInProgress` si une mutation exclusive est active |
| `SemanticIndexPathCoordination.testingAfterInitialDatabasePoolOpen` | crochet d'essai : après création du pool, avant migrations (création initiale seulement) |
| ordre de `withExclusiveInitialFileBootstrap` | indicateur de création en cours testé avant l'existence du fichier |
