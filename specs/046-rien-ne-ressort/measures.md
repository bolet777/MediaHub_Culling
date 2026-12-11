# Mesures slice 046 — détection « rien ne ressort »

## Conditions (TestMediaHubCulling — première moitié)

- Date d’exécution : 2026-12-11
- Code : `09e76ef` + outillage slice 046 non commité
- Machine : arm64 / Version 26.7.3 (build 25G342)
- Bibliothèque (court terme) : `/Users/cyril/Pictures/TestMediaHubCulling`
- Paquet modèle : `/Volumes/Photos/_DevTools/MediaHub_Culling/.vendor/semantic-msiglip-paquet-v2`
- Espace actif : `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768`
- Étiquettes : `specs/046-rien-ne-ressort/outils/labels-046-testmediahub.json` — **validées Cyril (7 requêtes)** ; PORTE T004 (τ / `calibrationRevision`) toujours ouverte
- Sigmoïde C-S : [outils/calibration-sigmoid-msiglip.md](outils/calibration-sigmoid-msiglip.md)
- PROVISOIRES — comparaison des règles seulement ; ne pas figer τ_abs/τ_gap/τ_z/τ_p
- τ probe (non figés) : τ_abs≈0.07456, τ_gap≈0.01186, τ_z≈3.90556, τ_p≈0.00986

## M1 — Corpus de requêtes

| Catégorie | Nombre | Liste (extrait) |
|-----------|--------|-----------------|
| Positives étiquetées | 5 | chat, plage, neige, repas au restaurant, fleurs |
| Négatives | 2 | éléphant, hélicoptère |

## M2 — Distribution des scores (par requête)

| Requête | Type | μ_q | σ_q | z₁ | z₁₀ | p₁ | s₁ | gap₁₋₁₀ | C-H1 | C-Z | C-S |
|---------|------|-----|-----|-----|------|-----|-----|--------|------|-----|-----|
| chat | positive | 0.01507 | 0.01713 | 6.19997 | 3.19549 | 0.64076 | 0.12130 | 0.05148 | clear | clear | clear |
| plage | positive | -0.01496 | 0.03620 | 3.22934 | 3.04974 | 0.17244 | 0.10196 | 0.00650 | weak | weak | clear |
| neige | positive | 0.01013 | 0.02689 | 3.57839 | 3.27399 | 0.25360 | 0.10636 | 0.00819 | weak | weak | clear |
| repas au restaurant | positive | -0.01672 | 0.03931 | 3.75915 | 3.16522 | 0.84056 | 0.13106 | 0.02335 | clear | weak | clear |
| fleurs | positive | 0.00968 | 0.01900 | 4.66932 | 3.41300 | 0.12294 | 0.09839 | 0.02387 | clear | clear | clear |
| éléphant | negative | -0.00891 | 0.01777 | 4.69722 | 3.05135 | 0.00986 | 0.07456 | 0.02925 | clear | clear | clear |
| hélicoptère | negative | -0.00517 | 0.02045 | 3.90556 | 3.32578 | 0.01001 | 0.07470 | 0.01186 | clear | clear | clear |

## M3 — Comparaison C-H1 / C-Z / C-ZH / C-S (τ probe P95 négatives)

| Règle | Faux « rien » (FNR) | Faux « quelque chose » (FPR) |
|-------|---------------------|------------------------------|
| C-H1 | 0.40000 | 1.00000 |
| C-Z | 0.60000 | 1.00000 |
| C-ZH | 0.60000 | 1.00000 |
| C-S | 0.00000 | 1.00000 |

### M3b — Balayage quantiles (négatives)

| Règle | Quantile | Seuil τ | FNR | FPR |
|-------|----------|---------|-----|-----|
| C-H1 | P90 | 0.07456 | 0.40000 | 1.00000 |
| C-H1 | P95 | 0.07456 | 0.40000 | 1.00000 |
| C-H1 | P99 | 0.07456 | 0.40000 | 1.00000 |
| C-Z | P90 | 3.90556 | 0.60000 | 1.00000 |
| C-Z | P95 | 3.90556 | 0.60000 | 1.00000 |
| C-Z | P99 | 3.90556 | 0.60000 | 1.00000 |
| C-ZH | P90 | 3.90556 | 0.60000 | 1.00000 |
| C-ZH | P95 | 3.90556 | 0.60000 | 1.00000 |
| C-ZH | P99 | 3.90556 | 0.60000 | 1.00000 |
| C-S | P90 | 0.00986 | 0.00000 | 1.00000 |
| C-S | P95 | 0.00986 | 0.00000 | 1.00000 |
| C-S | P99 | 0.00986 | 0.00000 | 1.00000 |

*Balayage M3b : seuils τ fixés par quantiles des **négatives** ; FNR/FPR dans le tableau recalculés sur positifs et négatives étiquetés — ne pas retenir un τ sur le FPR seul.*

### M3d — Rang des photos étiquetées (requêtes positives)

| Requête | Chemin relatif | Rang (1 = meilleur) |
|---------|----------------|---------------------|
| chat | `2025/03/IMG_8341.png` | 1 |
| chat | `2025/03/IMG_8341_EDITED.PNG` | 2 |
| chat | `2025/01/IMG_8156.HEIC` | 3 |
| chat | `2026/01/IMG_1660.heic` | 4 |
| chat | `2026/02/IMG_1660.HEIC` | 5 |
| chat | `2025/01/IMG_8152.HEIC` | 12 |
| chat | `2025/03/IMG_8333 (1).heic` | 13 |
| chat | `2025/01/IMG_8155.HEIC` | 26 |
| chat | `2026/01/IMG_1661.heic` | 27 |
| fleurs | `2025/07/IMG_9750 (1).heic` | 1 |
| fleurs | `2026/07/IMG_2726.heic` | 2 |
| fleurs | `2026/02/IMG_1800.heic` | 3 |
| fleurs | `2025/07/IMG_9751 (1).heic` | 4 |
| fleurs | `2026/02/IMG_1800_EDITED.heic` | 8 |
| fleurs | `2026/02/IMG_1798.heic` | 9 |
| fleurs | `2026/02/IMG_1799.heic` | 10 |
| fleurs | `2026/07/IMG_2787.heic` | 11 |
| fleurs | `2026/07/IMG_2788.heic` | 12 |
| fleurs | `2026/06/IMG_2539.heic` | 20 |
| fleurs | `2026/06/IMG_2558.heic` | 23 |
| fleurs | `2026/06/IMG_2559.heic` | 24 |
| fleurs | `2026/06/IMG_2549.heic` | 25 |
| fleurs | `2026/06/IMG_2559_EDITED.heic` | 26 |
| fleurs | `2025/09/IMG_0543 (1).heic` | 29 |
| neige | `2025/04/IMG_8442.HEIC` | 1 |
| neige | `2026/03/IMG_1964.heic` | 2 |
| neige | `2025/04/IMG_8443.HEIC` | 3 |
| neige | `2026/03/IMG_1963.heic` | 4 |
| neige | `2026/03/IMG_1938.HEIC` | 5 |
| neige | `2026/03/IMG_1895.heic` | 6 |
| neige | `2025/11/IMG_0862.HEIC` | 7 |
| neige | `2025/01/IMG_8272.HEIC` | 8 |
| neige | `2025/01/IMG_8273 (1).heic` | 9 |
| neige | `2026/03/IMG_1896.heic` | 10 |
| neige | `2025/02/IMG_8330.HEIC` | 11 |
| neige | `2025/04/IMG_8444.HEIC` | 12 |
| neige | `2026/03/IMG_2019.heic` | 13 |
| neige | `2025/02/IMG_8296.HEIC` | 14 |
| neige | `2025/11/IMG_0863.HEIC` | 15 |
| neige | `2025/02/IMG_8295.HEIC` | 16 |
| neige | `2026/03/IMG_1986.heic` | 18 |
| neige | `2026/03/IMG_2037.heic` | 19 |
| neige | `2026/03/IMG_1946.HEIC` | 20 |
| neige | `2025/01/IMG_8274 (1).heic` | 21 |
| neige | `2026/03/IMG_1941.HEIC` | 22 |
| neige | `2026/03/IMG_2005.heic` | 23 |
| neige | `2026/03/IMG_2003.heic` | 26 |
| neige | `2026/03/IMG_1998.heic` | 29 |
| neige | `2026/03/IMG_1943.HEIC` | 30 |
| plage | `2025/07/IMG_9995.HEIC` | 1 |
| plage | `2025/12/IMG_1346.HEIC` | 2 |
| plage | `2025/07/Edited/IMG_9995_EDITED.HEIC` | 3 |
| plage | `2025/07/IMG_9657.HEIC` | 4 |
| plage | `2025/07/IMG_0084 (1).heic` | 5 |
| plage | `2025/12/IMG_1348.heic` | 6 |
| plage | `2025/12/IMG_1347.heic` | 7 |
| plage | `2025/07/IMG_9624.HEIC` | 8 |
| plage | `2025/07/IMG_9958.HEIC` | 9 |
| plage | `2025/12/IMG_1344.HEIC` | 10 |
| plage | `2025/07/Edited/IMG_9996_EDITED.HEIC` | 11 |
| plage | `2025/12/Edited/IMG_1348_EDITED.HEIC` | 12 |
| plage | `2025/07/IMG_9996.HEIC` | 13 |
| plage | `2025/12/IMG_1343.heic` | 14 |
| plage | `2025/12/IMG_1540.HEIC` | 15 |
| plage | `2025/12/IMG_1345.HEIC` | 16 |
| plage | `2025/12/IMG_1541.HEIC` | 17 |
| plage | `2025/12/IMG_1342.heic` | 18 |
| plage | `2025/07/IMG_9992.HEIC` | 19 |
| plage | `2025/07/IMG_9658.HEIC` | 20 |
| plage | `2025/12/IMG_1505.HEIC` | 21 |
| plage | `2025/07/IMG_9643.HEIC` | 22 |
| plage | `2025/07/IMG_9990 (1).heic` | 23 |
| plage | `2025/07/IMG_9993.HEIC` | 24 |
| plage | `2025/07/Edited/IMG_9990_EDITED.HEIC` | 25 |
| plage | `2025/07/IMG_9990_EDITED.heic` | 26 |
| plage | `2025/07/Edited/IMG_9979_EDITED.HEIC` | 27 |
| plage | `2025/07/IMG_9979.HEIC` | 28 |
| plage | `2025/07/IMG_9573.HEIC` | 29 |
| plage | `2025/07/IMG_0001__7796B522_0.heic` | 30 |
| repas au restaurant | `2025/12/IMG_1461.HEIC` | 1 |
| repas au restaurant | `2025/12/IMG_1460.HEIC` | 2 |
| repas au restaurant | `2025/12/IMG_1459.HEIC` | 3 |
| repas au restaurant | `2026/07/IMG_2790.heic` | 4 |
| repas au restaurant | `2025/03/IMG_8350.HEIC` | 5 |
| repas au restaurant | `2026/07/IMG_2791.heic` | 6 |
| repas au restaurant | `2025/09/IMG_0508.heic` | 7 |
| repas au restaurant | `2025/06/IMG_9490.HEIC` | 8 |
| repas au restaurant | `2025/09/IMG_0504 (1).heic` | 9 |
| repas au restaurant | `2025/09/IMG_0505 (1).heic` | 10 |
| repas au restaurant | `2025/03/IMG_8348 (1).heic` | 11 |
| repas au restaurant | `2025/05/IMG_9298.HEIC` | 12 |
| repas au restaurant | `2025/09/IMG_0507 (1).heic` | 13 |
| repas au restaurant | `2025/08/IMG_0473 (1).heic` | 14 |
| repas au restaurant | `2026/07/IMG_2739.heic` | 15 |
| repas au restaurant | `2025/08/IMG_0472__8C897947_0.heic` | 16 |
| repas au restaurant | `2025/06/IMG_9491.HEIC` | 17 |
| repas au restaurant | `2025/07/IMG_9491.heic` | 18 |
| repas au restaurant | `2026/09/IMG_2907.heic` | 19 |
| repas au restaurant | `2025/03/IMG_8349 (1).heic` | 20 |
| repas au restaurant | `2025/08/IMG_0471 (1).heic` | 21 |
| repas au restaurant | `2025/04/IMG_8745.HEIC` | 22 |
| repas au restaurant | `2025/06/IMG_9492.HEIC` | 23 |
| repas au restaurant | `2025/07/IMG_9492.heic` | 24 |
| repas au restaurant | `2025/12/IMG_1456.HEIC` | 25 |
| repas au restaurant | `2026/09/IMG_2906.heic` | 26 |
| repas au restaurant | `2025/04/IMG_8744 (1).heic` | 27 |
| repas au restaurant | `2025/08/IMG_0425.HEIC` | 28 |
| repas au restaurant | `2026/01/IMG_1629.heic` | 29 |
| repas au restaurant | `2025/07/IMG_0148.HEIC` | 30 |

### M3e — Plages de seuils (5 positives + 2 négatives, FNR=FPR=0)

Critère « ressort » = **non weak** ; FNR = positif étiqueté marqué weak ; FPR = négatif non weak. Balayage exhaustif sur les métriques du journal (pas les quantiles M3b).

| Règle | Plage τ valide (séparation parfaite) | Marge (pire positif vs meilleur négatif) | Crédibilité (n=2 nég.) |
|-------|--------------------------------------|------------------------------------------|-------------------------|
| **C-H1** | τ_abs ∈ (0,07470 ; 0,09839], τ_gap ≤ 0,00650 (couple admissible) | s₁ : 0,0237 (fleurs 0,0984 − hélicoptère 0,0747) ; gap contraint par **plage** 0,0065 | Marge s₁ modeste ; bras gap très serré — 2 nég. insuffisants pour τ_gap |
| **C-Z** | **aucune** (plage z₁=3,23 chevauche éléphant z₁=4,70) | z₁ : −1,47 (overlap) | Chevauchement structurel plage / éléphant |
| **C-ZH** | **aucune** | — | Idem chevauchements z₁ + z₁₀ |
| **C-S** | τ_p ∈ (0,01001 ; 0,12294] | p₁ : **0,113** (fleurs 0,123 − max nég. 0,0100) | Marge large sur p₁ ; seulement 2 négatifs calibrés |

τ probe P95 négatives (M3) : **FPR=1,00** car p₁ nég. ≈ τ_p et gap/z trop permissifs → négatifs non détectés ; **FNR** élevé pour C-H1/C-Z sur **plage** et **neige** (gap &lt; 0,01 &lt; τ_gap probe).

### M3f — Cas limites métier

| Requête | Signal | Attente métier | Au τ probe |
|---------|--------|----------------|------------|
| **chat** (9 étiquettes, E≫9) | s₁=0,121, z₁=6,2, p₁=0,64, gap=0,051 | **Doit ressortir** (peu de vrais chats, tops nets) | clear (toutes règles) ✓ |
| **plage** / **neige** | gap₁₋₁₀ **0,0065** / **0,0082** (plateau) | **Ne pas** afficher « rien » | C-H1 **weak** à tort ; C-Z **weak** (z₁ bas) ; C-S **clear** ✓ |
| **plage** / **repas** (30/30 positives listées) | Toutes les étiquettes dans le **top 30** affiché | Positives **hors** top-30 probables ; **ne pas** inférer de rang de coupure depuis 30/30 | M3d utile pour FNR (top-50) seulement |

### M3c — Recommandation outillage (non PORTE T004)

- **Règle provisoire** : **C-S** (`p₁ < τ_p`) — seule règle avec plage τ large et FNR=0 sur les 5 positives au balayage.
- **τ_p provisoire (marge)** : ≈ **0,011** (juste au-dessus des p₁ négatifs 0,0099–0,0100) ; **cible conservatrice** ≈ **0,030** (~20 % de l’écart fleurs–négatif) — **ne pas** écrire dans `Sources/` ni figer `calibrationRevision`.
- **C-H1** reste une piste si τ_gap est abaissé (~**0,0065**) **et** τ_abs ∈ (~0,075 ; ~0,090) : corrige plage/neige mais paramètres 2D fragiles sur n=7.
- **C-Z / C-ZH** : **écarter** sur cet échantillon (plage vs éléphant).

**Librairie_Amateur (revalidation)** : corpus d’étiquettes élargi (négatives « presque match »), stabilité des plateaux (neige/plage/montagne), τ_p vs calibration HF, comparer C-S et C-H1 ajusté, confirmer FPR sur &gt;&lt;20 % couverture et essai manuel T004.

## M5 — Comparatif bibliothèques (extrait)

| Bibliothèque | Photos | % analysé v2 | Commentaire |
|--------------|--------|--------------|-------------|
| TestMediaHubCulling | 3455 | 96.6 % | outillage T002 |

## M4 — Recommandation et constantes code (PORTE T004 **provisoire** 2026-12-11)

| Champ | Valeur |
|-------|--------|
| Règle retenue (code) | **C-S en cosinus** : `weak` ⇔ `s₁ < τ_s` |
| τ_s (`absoluteBestScoreThreshold`) | **0,085** — entre meilleur négatif mesuré (0,075) et plus faible positif (0,098) ; ≈ **p₁ ≈ 0,03** via sigmoïde (mémoire [outils/calibration-sigmoid-msiglip.md](outils/calibration-sigmoid-msiglip.md)) |
| τ_gap / C-H1 | **Non branché** (plateaux plage/neige) |
| C-Z / C-ZH | **Écartés** (chevauchements z) |
| `calibrationRevision` | `046-provisoire-2026-12-11` |
| Seuil couverture bandeau | 0,20 (`minimumEligibleShareForWeakBanner`) |

**À revalider sur Librairie_Amateur complète (T003)** : τ_s, FPR/FNR élargis, stabilité plateaux, comparer à τ_p HF ; décision finale BQ-046-1.

**Signature validation seuil** : Cyril — **provisoire** 2026-12-11 (T004)

---

## M5 — Comparatif bibliothèques

| Bibliothèque | Photos | % analysé v2 | Commentaire |
|--------------|--------|--------------|-------------|
| TestMediaHubCulling | | | outillage |
| Librairie_Amateur | ~81 102 | **à l’exécution** | décision finale |

---

## Limites

- Mesures partielles sur Librairie **non concluantes** pour τ_abs/τ_gap.
- Tests unitaires par défaut **ne** remplacent pas M2–M4.
- Mac 8 Gio : hors périmètre sauf si l’utilisateur demande une passe dédiée.