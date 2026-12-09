# Contrat : versionnement `VectorSpace`

## Identité

- L’`id` d’un espace vectoriel est immuable une fois persisté dans `ai_vector_space`.
- Toute modification de `modelRevision`, `preprocessRecipe`, `tokenizerRevision`, `weightPrecision`, `dimension`, `normalization`, `schemaVersion` ou `modelBundleFingerprint` sous le **même** `id` est **refusée** (`vectorSpaceMetadataMismatch`).
- Un nouveau jeu de paramètres exige un **nouvel** `id` (ex. `test-mock-deterministic-v1` vs `msiglip-8952a4e-pillow-bicubic-v1-fp16-768`).

## Empreinte bundle

- `modelBundleFingerprint` = SHA256 du fichier manifeste JSON (`msiglip-image-fp16-bundle-manifest.json`) dans le dépôt de référence.
- Chargement encodeur : manifeste + hashes artefacts **avant** `MLModel` ; aucun réseau.

## Espaces simulés

- `isSimulated = true` (mock injecté) : vecteurs L2 valides mais **non** interchangeables avec l’espace Core ML réel.
- L’indexation refuse un décalage `encoder.isSimulated` / `vectorSpace.isSimulated`.

## Vecteurs

- Publication / lecture : FP16, longueur `dimension × 2`, valeurs finies, norme L2 ∈ [1 ± 0,02] pour `l2-unit`.