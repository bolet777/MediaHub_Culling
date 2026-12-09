# Modèle de données : Recette d’image v2

## Entités existantes (étendues)

### `VectorSpace` (`ai_vector_space`)

| Champ | v1 (actuel) | v2 (nouveau) |
|-------|-------------|--------------|
| `id` | `msiglip-8952a4e-pillow-bicubic-v1-fp16-768` | `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768` (proposé) |
| `preprocessRecipe` | `pillow-bicubic-v1` | `exif-thumb512-bicubic-v2` (proposé) |
| `modelBundleFingerprint` | `e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd` | **identique** |
| Autres champs | inchangés | inchangés |

**Contrainte** : un seul espace image **actif** par catalogue à un instant pour encodage + recherche (défini dans `SemanticIndex` / configuration app).

### `Embedding` (`ai_embedding`)

- Clé logique : `(asset_id, vector_space_id)`.
- v1 et v2 peuvent coexister pour la même photo ; au plus un vecteur **actif** servi par espace.
- États : `valid`, `stale`, `failed`, etc. (inchangé [etats-analyse](../041-indexation-semantique-locale-persistante/contracts/etats-analyse.md)).

### `SemanticTextBundle` (manifeste importé)

| Champ | Règle v2 |
|-------|----------|
| `pairedImageVectorSpaceID` | MUST égaler l’`id` v2 actif |
| Empreinte manifeste texte | Nouveau fichier ou version documentée à l’import |

### Couverture UI (agrégat, non table)

| Compteur | Définition |
|----------|------------|
| `analyzedV2` | Photos de la vue avec embedding `valid` espace v2 |
| `legacyV1Only` | `valid` v1 uniquement, pas de `valid` v2 |
| `pendingV2` | jamais encodé v2 ou `stale` / `failed` v2 |

## Transitions

```text
[vecteur v1 valid] + (bascule app v2) → non servi, compte legacyV1Only
[analyse v2] → vecteur v2 valid ; v1 reste en base jusqu’à purge optionnelle
[fichier modifié] → stale pour **tous** espaces concernés (règle 041)
```

## Pas de migration catalogue

- `catalog.sqlite` : **aucune** nouvelle colonne requise pour cette slice.
- `ai_` : **aucune** migration schéma ; INSERT espace v2 + embeddings v2.