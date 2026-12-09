# Contrat : Prétraitement image v2

## Étapes (ordre fixe)

1. Ouvrir `CGImageSource` avec cache désactivé.
2. Décoder via `CGImageSourceCreateThumbnailAtIndex` index 0 avec :
   - `kCGImageSourceCreateThumbnailFromImageAlways` = true
   - `kCGImageSourceCreateThumbnailWithTransform` = **true**
   - `kCGImageSourceThumbnailMaxPixelSize` = **512** (si porte M2 confirme ; sinon valeur mesurée)
3. Rejeter si dimensions dépassent plafonds documentés (`maxDecodePixels` équivalent).
4. Convertir en RGB 8 bits non prémultiplié (alpha aplati comme v1).
5. Redimensionner **bicubique** vers 256×256 (`PillowBicubicResize`).
6. Normaliser NCHW : mean 0,5 / std 0,5 par canal (identique v1).
7. Encoder Core ML image FP16, L2 unitaire.

## Critères de fidélité (acceptation)

| Mesure | Seuil |
|--------|-------|
| Invariance EXIF (paires synthétiques o=1 vs copie 3/6/8) | cosinus ≥ **0,99** |
| Proximité vs v1 sur photos **orientation 1** | médiane cosinus ≥ **0,995** (échantillon M2) |
| Recouvrement top-10 requêtes diagnostic | moyenne ≥ **7/10** vs v1 (M5) |

Pas d’égalité bitwise pixels avec Python.

## Formats

- JPEG, PNG, HEIC, HEIF (même admission que 042).
- DNG seul, GIF, WebP : refus inchangé.