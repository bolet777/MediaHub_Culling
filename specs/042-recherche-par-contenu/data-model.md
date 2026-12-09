# Modèle : Chercher par contenu dans l’interface

**Aucune table nouvelle. Aucune migration** de `catalog.sqlite` ni du fichier `ai_` de la 041. Tout ce qui suit est soit en mémoire, soit un fichier du paquet de modèle sous Application Support. La recherche **lit** les tables de la 041 ([data-model de la 041](../041-indexation-semantique-locale-persistante/data-model.md)) et n’y écrit jamais.

## Persistant : le paquet de modèle importé

Dossier : `Application Support/<app>/SemanticModel/<packageID>/`, où `<packageID>` est l’empreinte SHA-256 du manifeste de texte. Au plus **un** paquet actif ; un autre import le remplace après réussite complète.

| Élément | Contrainte |
|---|---|
| `msiglip-image-fp16-bundle-manifest.json` | Octets identiques à ceux de la 041 ; son SHA-256 égale `SemanticVectorSpace.msiglipImageFP16V1.modelBundleFingerprint`. |
| `msiglip-text-fp16-bundle-manifest.json` | Voir `TextModelBundleManifest`. |
| Artefacts listés par les deux manifestes | Chacun avec son SHA-256, dans le dossier du paquet ; aucun chemin absolu, aucun `..`, aucun lien qui sorte. |
| `.staging-<uuid>/` | Dossier d’attente d’un import en cours ou interrompu ; ignoré au chargement, nettoyé au prochain lancement. |

Rien d’autre n’est écrit : pas de préférence de mode (le mode du champ revient à « Nom » à chaque lancement), pas d’historique de requêtes, pas de cache de résultats.

## TextModelBundleManifest (fichier JSON du paquet)

| Champ | Contrainte |
|---|---|
| `manifestVersion` | Entier ; `1`. |
| `pairedImageVectorSpaceID` | Doit égaler `activeVectorSpace.id` (`msiglip-8952a4e-pillow-bicubic-v1-fp16-768`). |
| `modelRevision` | Doit égaler `activeVectorSpace.modelRevision`. |
| `dimension` | Doit égaler `activeVectorSpace.dimension` (768). |
| `normalization` | Doit égaler `activeVectorSpace.normalization` (`l2-unit`). |
| `weightPrecision` | `fp16` (la 042 n’accepte que celle-ci). |
| `tokenizerRevision` | Chaîne non vide (identité du jeu de jetons, ex. révision + empreinte de `tokenizer.json`). |
| `maxTokens` | Entier ; `64`. |
| `padTokenID`, `eosTokenID` | Entiers ; `1` et `1` pour mSigLIP. |
| `compiledModelRelativePath` | Dossier `.mlmodelc` dans le paquet. |
| `inputFeatureName` | `input_ids`, `int32`, forme `[1, maxTokens]`. |
| `outputFeatureName` | `embedding_normalise` ou `embedding` ; `float16` ou `float32`, forme `[1, dimension]` ou `[dimension]`. |
| `tokenizerArtifacts[]` | `relativePath`, `sha256`, `role` (`tokenizer-json`). |
| `artifacts[]` | `relativePath`, `sha256` — tous les fichiers du `.mlmodelc`. |
| `selfCheck[]` | Trois entrées : `text`, `expectedEmbedding` (768 nombres), `minCosine` (≥ 0,99). |

## En mémoire

### ContentQuery

| Champ | Contrainte |
|---|---|
| `text` | Texte validé après retrait des espaces de bord ; non vide ; au plus 500 caractères saisis. |
| `truncated` | Vrai si le découpage a dépassé 64 jetons. |
| `vector` | `[Float]` de 768 nombres finis, norme 1 ± 0,01 ; sinon la requête échoue (« réponse du modèle invalide »). |
| `generation` | Entier croissant ; une requête plus récente invalide les plus anciennes. |

### SearchCorpus

Instantané immuable des vecteurs servis d’**une** bibliothèque pour **un** espace et **un** catalogue.

| Champ | Contrainte |
|---|---|
| `catalogInstanceID` | UUID de `catalog_instance_id` ; un instantané d’un autre catalogue n’est jamais utilisé. |
| `vectorSpaceID` | Égal à l’espace actif. |
| `libraryID` | Bibliothèque affichée. |
| `rows` | Au plus `SearchCapacity.maxResidentVectors` = 130 000. Au-delà : construction refusée (`tooLarge`). |
| `assetIDs[i]`, `binding[i]` | `(libraryId, relPath, byteSize, mtime)` de la ligne `i`. |
| `matrix` | FP16 contigu, `rows × dimension`, jamais modifié après construction. |
| `token` | `(vectorSpaceID, encodingEpoch, validCount, maxUpdatedAt)` lu au moment de la construction. |

Règles : une ligne n’entre dans la matrice que si `state = valid` **et** le vecteur est valide (`SemanticVectorFP16.validate`). L’éligibilité à la requête est un second contrôle (voir `RankedEntry`).

### RankedEntry

| Champ | Contrainte |
|---|---|
| `entryIdentity` | `BrowseEntry.identity` (JPEG pour un couple). |
| `analyzedFileID` | Identité du fichier dont le vecteur a servi (égale `entryIdentity`). |
| `rank` | 1 à 200, sans trou. |
| `provenance` | `own` (fichier seul) ou `jpegOfCouple` (« calculée sur le JPEG »). |
| `score` | `Float` interne **jamais publié** vers l’interface. |

Éligibilité d’une entrée : photo `identity` présente dans le catalogue courant, bibliothèque visible, ligne du corpus pour ce `assetID`, `binding.matches(photo:)`, espace actif. Tout manquement → **non éligible** avec une raison de `IneligibleReason`.

### CoverageReport

| Champ | Contrainte |
|---|---|
| `entriesInView` (T) | Entrées présentées avant classement. |
| `eligible` (E) | Entrées éligibles. |
| `shown` (k) | `min(E, 200)`. |
| `ineligible[reason]` | Comptes par `pending`, `inProgress`, `failed`, `unsupported`, `stale` (à réanalyser), `notIndexed` (aucune ligne), `coveredByJPEG` (DNG d’un couple regroupé : **hors** T car pas une entrée), `coupleMemberWithoutOwnVector` (entrée DNG d’un couple affiché séparément ou filtré). |

Invariant : `E + Σ ineligible = T`.

### ContentSearchState

```mermaid
stateDiagram-v2
    [*] --> Inactive
    Inactive --> Preparing: Entrée (modèle prêt)
    Inactive --> Refused: modèle absent/invalide, bibliothèque trop grande
    Preparing --> Searching: modèle chargé
    Preparing --> Failed: chargement refusé
    Searching --> Result: classement publié
    Searching --> Failed: réponse invalide
    Result --> Searching: autre description, ou changement de vue/filtre (même vecteur)
    Result --> Refreshing: « Actualiser »
    Refreshing --> Result
    Result --> Inactive: pastille retirée, « Tout effacer », changement de bibliothèque
    Refused --> Inactive: fermeture du panneau
    Failed --> Inactive: fermeture du message
```

| État | Données publiées |
|---|---|
| `Inactive` | rien |
| `Preparing` | « Préparation du modèle… » |
| `Searching` | requête en cours (le résultat précédent reste affiché) |
| `Result` | `ContentQuery` (sans vecteur dans l’interface), `CoverageReport`, `newlyAnalyzedSinceQuery`, `ranked` |
| `Refused(reason)` | `noModel`, `modelInvalid(message)`, `modelUnavailable`, `tooLarge`, `libraryOffline`, `nothingAnalyzedInView` |
| `Failed(message)` | texte lisible, jamais une trace brute |

## Valeurs et règles pures (testables sans fenêtre)

| Fonction | Entrée → sortie |
|---|---|
| `SearchCut.limit` | 200 |
| `ContentRanking.rank(entries, corpus, photos, queryVector, visibleLibraries, spaceID)` | `(ranked: [RankedEntry], coverage: CoverageReport)` |
| `ExactScan.topK(matrix, query, mask, k)` | `[(row, score)]`, départage par chemin |
| `ContentSearchText.*` | libellés ; `forbiddenWords` |
| `SemanticModelStore.import(from:)` | `Result<StoredPackage, ImportRefusal>` |
