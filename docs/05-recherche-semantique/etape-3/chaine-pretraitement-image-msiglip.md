# Chaîne prétraitement image mSigLIP (référence Python exécutée)

Sources : `SiglipImageProcessor.from_pretrained(..., use_fast=False)`, corpus Crossmodal-3600 JPEG, chemins `evaluer.py` / `fidelite-corpus-msiglip.py`.

## Vérifié (code + mesures locales)

| Étape | Règle |
|-------|--------|
| Fichiers | JPEG RGB du corpus ; `Image.open(chemin)` puis **`convert("RGB")`** avant processeur (ou `do_convert_rgb` équivalent). |
| Orientation EXIF | **Non** appliquée explicitement (`ImageOps.exif_transpose` absent). PIL ouvre les pixels stockés ; l’échantillon `000411001ff7dd4f` n’a pas de tag Orientation. |
| Profil ICC | **Non** géré explicitement ; conversion RGB PIL standard. |
| Transparence | Corpus : pas d’alpha ; chemin RGB opaque. |
| Redimensionnement | **`resize` → (256, 256)** sans conserver le ratio (étirement). |
| Interpolation | **`resample=3`** → `PILImageResampling.BICUBIC` (bicubique Pillow). |
| Résolution | 256×256 pixels. |
| Réséchelle | `× 1/255` (`rescale_factor` ≈ 0,0039215686). |
| Normalisation | `(pixel - 0,5) / 0,5` par canal (`image_mean` / `image_std` = 0,5). |
| Disposition | **NCHW** float32 (`pixel_values` shape `[1, 3, 256, 256]`). |

Config figée : `etape-1/modeles/msiglip/preprocessor_config.json`.

## Hypothèses / limites

- **Bicubique Swift ≠ bicubique Pillow** : le prototype utilise `vImageScale_ARGB8888` + `kvImageHighQualityResampling` (≠ Pillow `BICUBIC`) ; la fidélité se juge par **tenseurs puis embeddings**, pas par le nom du filtre.
- **EXIF / ICC / alpha** : les fixtures synthétiques explorent le comportement hors corpus ; elles **ne** valident pas HEIC/DNG photothèque.
- Le corpus public ne représente pas les formats ni métadonnées d’une bibliothèque personnelle.

## Références caches

- Tenseurs Python : `etape-2/fidelite-corpus/pixels.npy` (3 600 × 3 × 256 × 256).
- Embeddings image FP16 : `etape-2/fidelite-corpus/embeddings/images_image_fp16.npy`.
- Lot 32 : indices dans `validation-32-images.json`.