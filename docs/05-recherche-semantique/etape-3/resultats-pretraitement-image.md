# Résultats — prétraitement image Swift (mSigLIP)

Prototype isolé (`/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/pretraitement-image-msiglip/`).
Critères figés : [criteres-pretraitement-image.md](criteres-pretraitement-image.md).
Chaîne Python de référence : [chaine-pretraitement-image-msiglip.md](chaine-pretraitement-image-msiglip.md).

## Implémentation Swift

| Étape | Choix |
|-------|--------|
| Décodage | ImageIO (`CGImageSource`) → `CGImage` |
| Orientation EXIF | **Non** transposée (aligné sur l’absence de `exif_transpose` côté Python) |
| RGB opaque | `kCGBitmapByteOrder32Big` / `premultipliedLast` puis canaux R,G,B |
| Redimensionnement | Étirement **256×256**, `vImageScale_ARGB8888` + `kvImageHighQualityResampling` |
| Normalisation | `× (1/255)` puis `(x - 0,5) / 0,5`, disposition **NCHW** float32 |
| Encodeur | `image-fp16.mlpackage` (CPU), sortie lue en float16 → float32 |

**Important :** le libellé « bicubique » ne garantit pas les mêmes pixels que Pillow `BICUBIC` (`resample=3`). Une passe initiale avec `CGContext.interpolationQuality = .high` donnait des cosinus embedding ~0,93 sur la phrase ; le passage **vImage** a restauré une fidélité utilisable.

## Synthèse des critères

| Niveau | Exigence | Verdict |
|--------|----------|---------|
| **A** — pixels | Rapport d’écarts, pas d’égalité bitwise imposée | **OK** — aucun cas `pixels_identiques` sur JPEG corpus ; cosinus tenseur médian lot32 **≈ 0,999** |
| **B** — embeddings | 1 image + lot32 : **0** image sous cosinus **0,99** | **Non tenu** — phrase **≥ 0,99** ; lot32 : **10 / 32** sous 0,99 (min **≈ 0,979**) |
| **C** — rappel 3 600 | Uniquement si B lot32 OK | **Non exigible** — mesure **informative** ci-dessous |

Les écarts embedding peuvent coexister avec un cosinus tenseur élevé (ex. lot32_4 : px **≈ 0,999**, emb **≈ 0,979**) : le modèle amplifie certaines divergences de resize.

## Niveau A/B — fichiers JSON

Chemins :

`/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/resultats-image/controle-{phrase,lot32,fixtures}.json`

| Jeu | Emb cos (médiane) | Px cos (médiane) | Prep médiane (ms) | Pic RSS (~octets) |
|-----|-------------------|------------------|-------------------|-------------------|
| Phrase `000411001ff7dd4f` | 0,993 | 0,998 | ~11,3 | ~4,0×10⁸ |
| Lot 32 | 0,993 | 0,999 | ~1,9 | ~4,0×10⁸ |
| Fixtures synthétiques | ~1,0 | ~1,0 | ~1,0 | ~4,0×10⁸ |

Phrase : `erreur_absolue_max` pixels **≈ 0,157**, emb cos **≈ 0,993**.

### Pires cas lot 32 (embedding)

| Clé | cos embedding | cos tenseur px |
|-----|---------------|----------------|
| lot32_4 | 0,979 | 0,999 |
| lot32_23 | 0,982 | 1,000 |
| lot32_18 | 0,983 | 1,000 |
| lot32_21 | 0,985 | 1,000 |
| lot32_1 | 0,988 | 0,996 |

### Fixtures (ciblées, **pas** validation HEIC/DNG réels)

| Fixture | Emb cos | Commentaire |
|---------|---------|-------------|
| paysage / portrait | ~1,0 | Dégradés PIL ; resize symétrique |
| exif_orient6 | 1,0 | EXIF synthétique ; Swift = Python (pixels identiques) |
| icc_srgb | 1,0 | Profil ICC embarqué synthétique |
| alpha_png | **≈ 0,980** | Écart attendu (PIL `convert("RGB")` vs composite ImageIO) |

## Niveau C — rappel informatif (lot32 **n’a pas** passé B)

Embeddings Swift : `donnees-image/embeddings-swift-pretraitement-fp16.bin` (3 600 × 768, concurrence **4**, encodeur inclus — ~34 s sur la session de mesure).

Référence image : cache `images_image_fp16.npy`. Texte : embeddings FP16 fr/en étape 2.

`rappel-pretraitement-swift.json` :

| Langue | Δ rappel@10 (Swift − ref) | Recouvrement top‑10 moyen |
|--------|---------------------------|---------------------------|
| FR | **+0,0016** | **90,0 %** |
| EN | **+0,0006** | **90,6 %** |

Écarts @10 **< 0,01** et recouvrement **≥ 90 %** : ordre de grandeur proche du cache FP16, **malgré** les 10 images lot32 sous 0,99. Ceci **ne** valide pas le critère C formel (condition B non remplie) ; cela montre que l’impact retrieval agrégé reste faible sur Crossmodal‑3600.

## Pistes (hors scope de ce bilan)

- Reproduire **exactement** Pillow `BICUBIC` en Swift (ou appeler une lib commune) pour viser 32/32 ≥ 0,99.
- Aligner explicitement la politique **EXIF / alpha** avec la photothèque (hors corpus JPEG public).

## Commandes

Voir [LISEZMOI.md](LISEZMOI.md#prétraitement-image-swift-étape-3c) et `executer-controle-pretraitement-image.sh`.