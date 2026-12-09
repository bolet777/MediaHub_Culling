# Mesures slice 043 — recette d'image v2

## Conditions
- Configuration : **Release** (`swift test -c release`)
- Date d’exécution : 2026-12-09 (test `ImageRecipeV2MeasuresOptInTests`, 124,7 s)
- Code : commit git `64cd23b` + modifications locales non commitées (outils de mesure) ; `Tests/CullingMediaTests/ImageRecipeV2MeasuresOptInTests.swift`, `Tests/Support/ImageRecipeV2MeasureSupport.swift`, garde-fou Release `Tests/MediaHubCullingTests/ContentSearchLimitsLayoutTests.swift`
- Machine : boletm5.local — **Apple M5 Pro**, 64 Gio RAM, macOS 26.7.3
- Bibliothèque : /Users/cyril/Pictures/TestMediaHubCulling (lecture seule, empreinte vérifiée)
- Paquet modèle : /Volumes/Photos/_DevTools/MediaHub_Culling/.build/culling-042-paquet-demo
- Espace image actuel : `msiglip-8952a4e-pillow-bicubic-v1-fp16-768` / `pillow-bicubic-v1`
- Compute Units Core ML : **cpuOnly** (comme production 041)
- Échantillon M1 : 30 JPEG, 30 HEIC, 10 PNG (graines fixes)

## M1 — Décomposition du temps par photo (ms)
| Phase | médiane (ms) | p90 (ms) |
|-------|--------------|----------|
| decodeImageIO | 1.67 | 6.04 |
| colorToRGB | 65.64 | 176.01 |
| resize256 | 47.25 | 99.28 |
| normalizeTensor | 0.07 | 0.08 |
| coreML | 17.48 | 17.75 |
| indexWrite | 0.27 | 0.30 |
| total | 167.79 | 294.46 |

<details><summary>Résolutions échantillon M1 (70 fichiers)</summary>

  - 2025/06/R0002532.JPG : 6000×4000
  - 2026/02/308CB688-A605-4C44-A2A3-AE5645C6CA55.jpg : 3840×2160
  - 2025/06/Edited/R0002523_EDITED.JPG : 5049×3366
  - 2025/06/R0002535.JPG : 6000×4000
  - 2025/07/IMG_0111.JPG : 1200×1600
  - 2025/07/R0003301.jpg : 6000×4000
  - 2025/05/IMG_7512.jpeg : 2530×3776
  - 2025/08/Edited/IMG_0356_EDITED.JPG : 711×556
  - 2026/07/E1EA8B9C-D9EA-4AFE-8D42-F0256BFFA98A.jpg : 3840×2160
  - 2025/06/R0002541.JPG : 6000×4000
  - 2025/06/R0002523.JPG : 6000×4000
  - 2026/02/IMG_1793_EDITED.jpeg : 1179×372
  - 2025/06/IMG_27D065E7-7596-4085-B6F7-79C02E7996DC.JPEG : 4032×3024
  - 2025/05/IMG_9285_EDITED.jpeg : 1179×1710
  - 2026/04/IMG_2374_EDITED.jpeg : 1179×1457
  - 2025/08/IMG_0356.JPG : 1072×656
  - 2026/10/B654D9C9-3AD8-4A9F-994D-CC7309E974D8.jpg : 3664×2062
  - 2025/06/R0002533.JPG : 6000×4000
  - 2025/09/ESAB0392.JPEG : 4032×3024
  - 2025/08/IMG_0356_EDITED.jpeg : 711×556
  - 2025/07/IMG_9835.JPG : 4096×2304
  - 2025/06/DSCN3522.JPG : 2736×3648
  - 2025/08/IMG_0190_EDITED.jpeg : 2066×3672
  - 2026/07/IMG_2755.jpg : 4032×3024
  - 2025/08/IMG_6A4E7C5B-8EC6-42AB-AED9-DD95EAA174E7.JPEG : 4032×3024
  - 2026/10/IMG_2968_EDITED.jpeg : 1179×1700
  - 2025/06/Edited/R0002520_EDITED.JPG : 5187×3458
  - 2025/02/IMG_8298.JPG : 1254×1301
  - 2026/06/IMG_2519_EDITED.jpeg : 1179×2540
  - 2025/05/IMG_7515.jpeg : 4032×3024
  - 2025/07/IMG_9704 (1).heic : 5712×4284
  - 2025/02/IMG_8306.HEIC : 5712×4284
  - 2025/04/IMG_20250410_0068.HEIC : 4032×1858
  - 2026/07/IMG_2745.heic : 5712×4284
  - 2026/01/IMG_1618.HEIC : 5712×4284
  - 2025/11/IMG_0839 (1).heic : 4032×3024
  - 2026/11/IMG_3167_EDITED.heic : 4284×5712
  - 2025/12/IMG_1546.HEIC : 5712×4284
  - 2025/11/IMG_0840 (1).heic : 4032×3024
  - 2026/06/IMG_2528.heic : 3088×2316
  - 2025/08/IMG_0432.HEIC : 4032×3024
  - 2025/07/IMG_9499.HEIC : 5712×4284
  - 2026/06/IMG_2557_EDITED.heic : 4284×5712
  - 2025/08/IMG_0380 (1).heic : 5712×4284
  - 2026/07/IMG_2742.heic : 5712×4284
  - 2025/06/IMG_9447.HEIC : 5712×4284
  - 2026/09/IMG_2919.heic : 5712×4284
  - 2025/07/IMG_9676.HEIC : 5712×4284
  - 2025/07/IMG_9705 (1).heic : 4032×3024
  - 2025/12/IMG_1315.HEIC : 4032×3024
  - 2025/08/IMG_0318.HEIC : 5712×4284
  - 2025/07/IMG_0081.HEIC : 5712×4284
  - 2025/07/IMG_9543 (1).heic : 4032×3024
  - 2026/11/IMG_3167.heic : 5712×4284
  - 2025/12/IMG_1429.HEIC : 4032×3024
  - 2025/12/IMG_1492.HEIC : 5712×4284
  - 2025/06/IMG_9375.HEIC : 5712×4284
  - 2026/01/IMG_1647_EDITED.heic : 3024×4032
  - 2026/04/IMG_2230.heic : 3088×2316
  - 2026/08/IMG_2854.heic : 4032×3024
  - 2025/05/Edited/IMG_9302_EDITED.PNG : 1179×1127
  - 2025/11/IMG_1124.PNG : 1179×2556
  - 2025/05/IMG_9234.PNG : 1179×2556
  - 2026/07/IMG_2699.png : 1179×2556
  - 2025/10/IMG_0736.PNG : 1179×2556
  - 2025/07/IMG_9823.PNG : 1179×2556
  - 2026/04/1A41E9AC-6774-47DB-9661-3D62F8C20729.png : 1086×1448
  - 2025/11/IMG_1123.PNG : 1179×2556
  - 2025/05/Edited/IMG_9305_EDITED.PNG : 1179×1155
  - 2025/11/IMG_0837.PNG : 1179×2556

</details>

## M2 — Options de décodage (fidélité cosinus vs recette actuelle)
| Chemin | temps médian (ms) | cosinus vs actuel (o=1) | cosinus vs PIL redressé (o≠1) |
|--------|-------------------|-------------------------|-------------------------------|
| `fullres-notransform` | 177.18 | méd 1.00 (n=20) | méd 0.92 min 0.77 (n=12) |
| `thumb512-notransform` | 68.47 | méd 1.00 (n=20) | méd 0.92 min 0.76 (n=12) |
| `thumb512-transform` | 67.92 | méd 1.00 (n=20) | méd 1.00 min 0.99 (n=12) |
| `thumb256-notransform` | 66.73 | méd 0.97 (n=20) | méd 0.89 min 0.78 (n=12) |
| `thumb256-transform` | 66.20 | méd 0.97 (n=20) | méd 0.97 min 0.95 (n=12) |

Limite HEIC / PIL : la « référence PIL redressée » utilise ici un PNG upright exporté par ImageIO (`CreateThumbnailWithTransform`), pas Pillow sur HEIC. Les écarts de profil de couleur peuvent biaiser le cosinus.

## M3 — Parallélisme (débit encodage, Release)
| Tâches parallèles | photos | durée (s) | photos/s |
|-------------------|--------|-----------|----------|
| 1 | 20 | 0.85 | 23.56 |
| 2 | 20 | 0.59 | 33.79 |
| 4 | 20 | 0.35 | 56.84 |
| 8 | 20 | 0.31 | 64.15 |

Charge CPU : non instrumentée dans ce test (pas d’échantillonnage `host_statistics`).
Fluidité fil principal UI : **non mesuré** (pas de fenêtre AppKit dans ce test).

## M4 — Invariance orientation (cosinus original vs copie tournée EXIF)
| Recette | tag EXIF | médiane cosinus | minimum |
|---------|----------|-----------------|---------|
| `fullres-notransform` | 3 | 0.86 | 0.64 |
| `fullres-notransform` | 6 | 0.88 | 0.74 |
| `fullres-notransform` | 8 | 0.88 | 0.70 |
| `thumb512-notransform` | 3 | 0.87 | 0.66 |
| `thumb512-notransform` | 6 | 0.87 | 0.73 |
| `thumb512-notransform` | 8 | 0.88 | 0.72 |
| `thumb512-transform` | 3 | 1.00 | 0.97 |
| `thumb512-transform` | 6 | 1.00 | 0.97 |
| `thumb512-transform` | 8 | 1.00 | 0.99 |
| `thumb256-notransform` | 3 | 0.86 | 0.64 |
| `thumb256-notransform` | 6 | 0.87 | 0.76 |
| `thumb256-notransform` | 8 | 0.87 | 0.71 |
| `thumb256-transform` | 3 | 0.99 | 0.94 |
| `thumb256-transform` | 6 | 0.99 | 0.96 |
| `thumb256-transform` | 8 | 0.99 | 0.96 |

Critère d’acceptation orientation proposé : cosinus ≥ 0,99 entre original o=1 et copie tournée pour la recette retenue.

## M5 — Recouvrement top-10 (actuelle vs variante)
| Requête | `thumb512-transform` | `thumb256-transform` |
|---------|---------------------|----------------------|
| chien | 9/10 | 7/10 |
| une photo d'un chien | 9/10 | 9/10 |
| a dog | 9/10 | 8/10 |
| chat | 9/10 | 9/10 |
| mer | 9/10 | 8/10 |
| montagne | 9/10 | 7/10 |
| enfant | 10/10 | 9/10 |
| voiture | 9/10 | 9/10 |

## M6 — Indexeur production Release (opt-in T011 / SC-004)

**Chemin** : même `SemanticIndexer` que l’application (`SemanticIndexingCoordinator`), pas la fenêtre AppKit (T012 chronomètre UI : **à faire par l’utilisateur**).

| Workers | photos | durée (s) | photos/s | RSS (Mo) |
|---------|--------|-----------|----------|----------|
| 1 | 100 | 10,85 | **9,22** | 444 |
| 2 | 100 | 6,51 | 15,37 | 449 |
| 4 | 100 | 5,12 | **19,55** | 458 |

- **Date** : 2026-12-09 (clôture slice 043)
- **Commande** : `swift build -c release` puis `MEDIAHUB_IMAGE_RECIPE_V2_INDEXER_THROUGHPUT=1` + `SemanticIndexerProductionThroughputOptInTests` (journal `.build/slice043-optin-indexer-throughput.log`)
- **Bibliothèque** : `/Users/cyril/Pictures/TestMediaHubCulling` (lecture seule, empreinte vérifiée)
- **Accélération 4 / 1** : ×**2,12** (pas ×4 : écriture index, limiteur global 4 slots, modèle I/O partagé)
- **Écart vs M3** : M3 micro-benchmark encodage seul ≈ **57** photos/s (4 workers, 20 photos) ; M6 inclut persistance index + recréation d’index entre passes → débit plus bas mais représentatif du pipeline production.
- **Estimations** (débit 4 workers) : ~3 300 photos → **169 s** ; ~81 000 photos → **4 144 s** (~1,15 h)

## B2 — Diagnostic Swift v2 vs Python `exif_transpose` (clôture)

**Test** : `ContentSearchRealLibraryDiagnosticOptInTests.testRealLibraryReadOnlyDiagnosticOptIn` en **Release**, `MEDIAHUB_REAL_LIBRARY_SAMPLE=128` (tout l’échantillon est JPEG/PNG, 128/128 fichiers éligibles PIL).

| Filtre | n | cosinus min | cosinus médiane | sous 0,99 |
|--------|---|-------------|-----------------|-----------|
| **Toutes paires** | 128 | **0,9442** | **0,9919** | 54 |
| orientation EXIF = 1 | 112 | 0,9442 | 0,9919 | 48 |
| orientation EXIF ≠ 1 | 16 | **0,9808** | **0,9929** | 6 |

- **Référence Python** : `SiglipImageProcessor` + `ImageOps.exif_transpose` + Core ML `image-fp16.mlpackage` (POC étape 2) — **≠** chaîne Swift `thumb512-transform` (ImageIO vignette + transform), comme documenté en M2.
- **Verdict** : **alignement sémantique suffisant** pour valider la direction (médiane ~0,99 ; photos orientées **mieux** que la médiane globale sur ce tirage). **Pas** d’équivalence stricte bit-à-bit (min global 0,94 ; 42 % des paires sous 0,99). Recouvrement top-10 requêtes fixes : **8,5/10** en moyenne (11 requêtes).
- **HEIC** : hors comparaison PIL (non relu dans cette passe).
- **Journal** : `.build/slice043-optin-diagnostic.log` ; rapport `.build/mediahub-real-library-diagnostic-report.txt`
