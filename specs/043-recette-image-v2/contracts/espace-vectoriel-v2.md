# Contrat : Espace vectoriel image v2

## Identité

| Attribut | Valeur |
|----------|--------|
| `id` | `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768` |
| `preprocessRecipe` | `exif-thumb512-bicubic-v2` |
| `modelRevision` | `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6` |
| `modelBundleFingerprint` | `e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd` |
| `dimension` | 768 |
| `normalization` | `l2-unit` |
| `weightPrecision` | `fp16` |

## Versionnement

- L’espace v1 reste en base ; **interdit** de modifier ses métadonnées.
- Tout vecteur v1 MUST NOT être retourné par `servedEmbeddingRecord` / corpus recherche lorsque l’espace actif est v2.

## Migration utilisateur

- Action requise : relancer « Analyser le contenu des photos » (réindexation v2).
- Pas de conversion automatique v1 → v2 (pipelines différents).

## Tests de preuve

- Mutation : forcer `activeVectorSpaceID = v2` avec seulement embedding v1 présent → recherche vide / compteur legacy.
- Golden : même fichier, v1 vs v2 vecteurs **différents** (cosinus < 1 sur photo orientation ≠ 1).