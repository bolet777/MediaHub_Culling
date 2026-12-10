# Mesures slice 044 — analyse arrière-plan

## Conditions

- Configuration : **Release** (`swift test -c release --filter BackgroundAnalysisMeasuresOptInTests`)
- Date d’exécution : **2026-12-10** (~11:36 local, réexécution étape 0 décomposition)
- Code : modifications locales slice 044 (non commitées)
- Machine : **Apple M5 Pro**, **64 Go** RAM, **macOS 26.7.3**
- Bibliothèque : `/Users/cyril/Pictures/TestMediaHubCulling` (lecture seule, empreinte vérifiée)
- Paquet modèle : `/Volumes/Photos/_DevTools/MediaHub_Culling/.vendor/semantic-msiglip-paquet-v2`
- Espace actif : v2 (`msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768`)
- Workers de référence : 4 (nominal thermique)
- Journal : `.build/slice044-background-analysis-measures.log`

---

## M7 — Décomposition pipeline **application** (ms/photo)

| Phase | médiane (ms) | p90 (ms) |
|-------|--------------|----------|
| attente admission | 0,000 | 0,001 |
| attente FileActivitySerializer | 0,001 | 0,002 |
| decode + preprocess v2 (total) | **215,949** | **231,274** |
| dont **decode ImageIO miniature** | **213,495** | **228,389** |
| dont **bicubique + RGB + normalisation** | **2,713** | **2,914** |
| coreML image | 17,976 | 27,877 |
| indexWrite + commit | 0,571 | 0,634 |
| attente SemanticHeavyEncodingLimiter | 0,000 | 0,001 |
| **total** | **237,805** | **255,108** |

**Par format (sous-échantillon phase, médiane)** :

| Format | decode ImageIO (ms) | bicubique + suite (ms) |
|--------|---------------------|-------------------------|
| JPEG | 20,898 | 2,043 |
| HEIC | 214,710 | 2,716 |

_Méthode : `BackgroundAnalysisMeasuresOptInTests`, 120 photos encodées, 4 workers, instrumentation `MSigLIPImagePreprocessorV2` (décomposition) + `SemanticIndexer+Workers`._

**Parts du total (médiane)** : admission 0 % ; verrou 0 % ; **decode ImageIO ~90 %** ; post-decode bicubique ~1 % ; Core ML ~8 % ; index ~0,2 % ; limiteur 0 %.

**Étape 0 — part dominante** : **decode ImageIO (miniature EXIF)** domine le prétraitement (~214 ms/photo sur l’agrégat global, ~90 % du temps total). La voie **bicubique + conversion + normalisation** est négligeable (~2,7 ms). L’écart **JPEG vs HEIC** vient presque entièrement du decode (~21 ms vs ~215 ms) ; le post-decode est stable (~2 ms). L’échantillon phase est majoritairement HEIC, ce qui tire la médiane globale vers HEIC.

---

## M8 — Débit indexeur app (photos/s)

| Workers | photos | durée (s) | photos/s | RSS (Mo) |
|---------|--------|-----------|----------|----------|
| 1 | 500 | 60,21 | **8,30** | 281 |
| 4 | 500 | 28,27 | **17,69** | 283 |

_Objectif comparatif : M6 043 ≈ 19,5 photos/s sur 100 photos — **proche** (écart ~9 % sur cette passe 500 photos)._

---

## M9 — Goulet dominant

| Hypothèse | % temps total (estimé) | Conclusion |
|-----------|------------------------|------------|
| Persistance index | ~0,2 % | **Écarté** |
| Limiteur / slots | ~0 % | **Écarté** |
| FileActivitySerializer | ~0 % | **Écarté** |
| Post-decode bicubique | **~1 %** | **Écarté** |
| **Decode ImageIO (HEIC surtout)** | **~90 %** | **Goulet dominant** |
| Core ML | ~8 % | Secondaire |

**Synthèse (57 → ~17,7 photos/s)** : l’écart avec M3 (~57 photos/s) ne vient **pas** de SQLite, du verrou fichier ni du limiteur. **M3** mesurait l’**encodage micro** seul : 20 **JPEG**, recette `thumbnail512WithTransform`, **sans** index SQLite, **sans** admission/verrous, débit = `photos / temps mur` sur `pipelineToVector` (decode + resize historique + Core ML). **M6/M7** mesurent l’**indexeur production** (persistance + coordination) sur un mix bibliothèque réel **riche en HEIC** où le decode miniature ImageIO coûte ~215 ms/photo vs ~21 ms en JPEG.

**Optimisation justifiée ?**  
- **Non** sur index / limiteur / bicubique seul (aucune ligne > 40 % hors decode).  
- **Oui en principe** sur le **decode miniature** (HEIC en priorité) — **hors périmètre** de cette passe ; toute optimisation doit produire des vecteurs identiques à la recette v2 actuelle.

---

## M10 — Réactivité interactive pendant analyse

| Essai | Métrique | Résultat | Budget |
|-------|----------|----------|--------|
| Défilement grille (hors écran) | écart max fil principal (ms) | **à faire par l’utilisateur** (Release, analyse en cours) | ≤ 16 ms (cible 012/043) |
| Recherche Contenu | temps première réponse / blocage perçu | **à faire par l’utilisateur** pendant analyse | non bloquant |

_Pas de sonde grille automatique sous charge indexation dans ce test opt-in — voir checklist essai manuel._

---

## Référence 043 (déjà mesuré)

- M3 encodage seul ~57 photos/s (4 workers, **20 JPEG**, micro-benchmark).
- M6 pipeline indexeur ~19,5 photos/s (4 workers, 100 photos).
- ~81 000 photos @ 17,7–19,5/s → **~69–76 min**.