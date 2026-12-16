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

## M6 — Revalidation sur grande bibliothèque (2026-12-16)

Mesure réduite : seulement s₁ (meilleur cosinus) et s₁₀, ce que la règle C-S utilise. L'outil opt-in complet (`testWeakMatchMeasuresOnRealLibraryOptIn`) a été arrêté après 16 min sans résultat en debug (calcul μ/σ et classement par entrée sur 81 102 photos, pour chaque requête).

### Conditions

- Code : `5487c74` ; test temporaire hors dépôt (`ExactScan.topK`, `allowedRows: nil`, k = 10), 25 s en debug.
- Bibliothèque : `/Volumes/Photos/Photos/Librairie` — 81 102 photos, 80 910 vecteurs servis dans le corpus.
- **Écart de nommage** : M5 ci-dessous attribue « ~81 102 » à `Librairie_Amateur` ; dans le catalogue, `Librairie_Amateur` compte 12 374 photos (9 971 vecteurs v2) et c'est `Librairie` qui en compte 81 102.
- Catalogue : copie du catalogue de l'app (conteneur sandbox), application fermée ; le catalogue réel n'a pas été ouvert en écriture.
- Espace : `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768`.
- Sous-ensembles : tirages aléatoires fixes (graine 46) de 12 000 et 3 455 lignes du même corpus, pour isoler l'effet de la taille.
- **Aucune étiquette** : « absurde / absente supposée » est une supposition, pas une vérité terrain. Les meilleures photos n'ont pas été regardées.

### Scores

| Requête | Type | s₁ (81 102) | z₁ (81 102) | s₁₀ (81 102) | s₁ (12 000) | s₁ (3 455) | Meilleure photo |
|---------|------|-------------|-------------|--------------|-------------|------------|-----------------|
| chien | liste par défaut (non étiquetée) | 0,1088 | 5,47 | 0,0995 | 0,1071 | 0,0896 | `2017/07/IMG_3140.JPG` |
| chat | liste par défaut (non étiquetée) | 0,1213 | 6,40 | 0,1071 | 0,1123 | 0,0920 | `2025/03/IMG_8341.png` |
| plage | liste par défaut (non étiquetée) | 0,1087 | 4,17 | 0,1030 | 0,1060 | 0,0950 | `2017/07/IMG_2540.JPG` |
| neige | liste par défaut (non étiquetée) | 0,1267 | 4,06 | 0,1202 | 0,1214 | 0,1137 | `2013/02/IMG_2154.JPG` |
| voiture | liste par défaut (non étiquetée) | 0,1069 | 5,59 | 0,0908 | 0,0956 | 0,0956 | `2024/07/IMG_6351.HEIC` |
| bébé | liste par défaut (non étiquetée) | 0,1162 | 3,34 | 0,1120 | 0,1161 | 0,1050 | `2004/04/DSC00340.JPG` |
| gâteau d'anniversaire | liste par défaut (non étiquetée) | 0,1261 | 5,03 | 0,1135 | 0,1149 | 0,1148 | `2007/09/anniv2.jpg` |
| montagne | liste par défaut (non étiquetée) | 0,1189 | 5,19 | 0,1125 | 0,1058 | 0,0852 | `2013/08/P1160767.JPG` |
| coucher de soleil | liste par défaut (non étiquetée) | 0,1265 | 4,83 | 0,1203 | 0,1258 | 0,1203 | `2023/07/IMG_2865.HEIC` |
| repas au restaurant | liste par défaut (non étiquetée) | 0,1311 | 4,53 | 0,1198 | 0,1222 | 0,1155 | `2025/12/IMG_1461.HEIC` |
| fleurs | liste par défaut (non étiquetée) | 0,1088 | 5,10 | 0,0996 | 0,0996 | 0,0960 | `2024/07/Edited/IMG_6357_EDITED.HEIC` |
| vélo | liste par défaut (non étiquetée) | 0,1219 | 5,46 | 0,1116 | 0,1117 | 0,1075 | `2017/07/IMG_3128.JPG` |
| éléphant | liste par défaut (non étiquetée) | 0,1144 | 6,52 | 0,1059 | 0,1087 | 0,1087 | `2009/02/IMG_0888.jpg` |
| hélicoptère | liste par défaut (non étiquetée) | 0,1121 | 5,70 | 0,0892 | 0,1029 | 0,0856 | `2009/02/IMG_0426.JPG` |
| pyramide | liste par défaut (non étiquetée) | 0,1159 | 4,96 | 0,1017 | 0,1065 | 0,0961 | `2014/09/IMG_5261 (2).JPG` |
| astronaute | liste par défaut (non étiquetée) | 0,1236 | 5,64 | 0,1116 | 0,1154 | 0,1067 | `2019/07/IMG_3512.HEIC` |
| zxqv | absurde / absente supposée | 0,0900 | 4,48 | 0,0812 | 0,0804 | 0,0798 | `2022/01/IMG_9722.HEIC` |
| girafe rose | absurde / absente supposée | 0,1066 | 5,68 | 0,0803 | 0,1066 | 0,0708 | `2010/09/P1090012.JPG` |
| asdfghjkl | absurde / absente supposée | 0,0993 | 5,17 | 0,0849 | 0,0840 | 0,0840 | `2023/03/IMG_1862.PNG` |
| qwerty uiop | absurde / absente supposée | 0,1240 | 7,50 | 0,0933 | 0,1070 | 0,0757 | `2020/11/Edited/IMG_7197_EDITED.PNG` |
| licorne violette | absurde / absente supposée | 0,0777 **weak** | 5,23 | 0,0691 | 0,0713 | 0,0622 | `2015/09/IMG_7568.JPG` |
| sous-marin jaune | absurde / absente supposée | 0,0932 | 4,45 | 0,0895 | 0,0911 | 0,0911 | `2011/05/IMG_2248.JPG` |
| dinosaure | liste par défaut (non étiquetée) | 0,1233 | 6,10 | 0,1069 | 0,1112 | 0,1112 | `2026/02/IMG_1793_EDITED.jpeg` |
| kangourou | liste par défaut (non étiquetée) | 0,1330 | 6,89 | 0,1011 | 0,1330 | 0,1330 | `2007/11/Edited/IMAGE_218_EDITED.jpg` |
| pingouin | liste par défaut (non étiquetée) | 0,1130 | 5,53 | 0,1010 | 0,1041 | 0,0939 | `2012/02/IMG_4767.JPG` |
| tour Eiffel | liste par défaut (non étiquetée) | 0,1327 | 6,71 | 0,1269 | 0,1207 | 0,1175 | `2005/04/Edited/DSC02606_EDITED.JPG` |
| chameau dans le désert | absurde / absente supposée | 0,0815 **weak** | 6,50 | 0,0556 | 0,0589 | 0,0228 | `2005/09/DSC03202.JPG` |
| xyz 123 | absurde / absente supposée | 0,0982 | 5,60 | 0,0691 | 0,0721 | 0,0721 | `2018/09/IMG_1341.PNG` |

**weak** = s₁ < 0,085 (τ_s actuel) → bandeau affiché. **z₁** = (s₁ − μ) / σ, μ et σ (écart-type de population) sur les scores de toutes les photos analysées de la bibliothèque, même définition que M2 (ajouté le 2026-12-16).

### Étiquettes (Cyril, 2026-12-16, meilleure photo seulement)

| Requête | s₁ (81 102) | Meilleure photo | Verdict |
|---------|-------------|-----------------|---------|
| kangourou | 0,1330 | `2007/11/Edited/IMAGE_218_EDITED.jpg` | **positive** (un kangourou) |
| tour Eiffel | 0,1327 | `2005/04/Edited/DSC02606_EDITED.JPG` | **positive** (la tour Eiffel) |
| éléphant | 0,1144 | `2009/02/IMG_0888.jpg` | **positive** (un éléphant) |
| chien | 0,1088 | `2017/07/IMG_3140.JPG` | **positive** |
| plage | 0,1087 | `2017/07/IMG_2540.JPG` | **positive** |
| fleurs | 0,1088 | `2024/07/Edited/IMG_6357_EDITED.HEIC` | **positive** |
| voiture | 0,1069 | `2024/07/IMG_6351.HEIC` | **positive** (plus faible positive étiquetée) |
| girafe rose | 0,1066 | `2010/09/P1090012.JPG` | **approchante** : grands poteaux roses, pas de girafe |
| qwerty uiop | 0,1240 | `2020/11/Edited/IMG_7197_EDITED.PNG` | **littérale** : lettres au hasard dans une capture de SMS |
| zxqv | 0,0900 | `2022/01/IMG_9722.HEIC` | **négative** : un train portant l'inscription « Zou » |

Sur cette bibliothèque : plus faible positive 0,1069 (voiture) ; plus forte négative étiquetée 0,0900 (zxqv) ; négatives supposées non regardées jusqu'à 0,0993 (asdfghjkl). La requête approchante girafe rose (0,1066) est à 0,0003 de la plus faible positive : **aucun seuil sur s₁ ne les sépare**. Éléphant, négative en M2 (bibliothèque de 3 455 photos), est une positive ici.

### Constats

1. **s₁ croît avec la taille de la bibliothèque**, pour les requêtes vraies comme absurdes : montagne 0,085 → 0,106 → 0,119 ; qwerty uiop 0,076 → 0,107 → 0,124 ; zxqv 0,080 → 0,080 → 0,090. Un τ_s absolu calibré sur ~3 400 photos est trop bas pour 81 000.
2. **Au τ_s actuel (0,085), sur 81 102 photos, 2 requêtes absurdes sur 8 déclenchent le bandeau** (licorne violette, chameau dans le désert). zxqv (0,090) ne le déclenche pas, ce qui explique l'essai manuel de la slice 079.
3. **Chevauchement** : des requêtes absurdes atteignent 0,107 (girafe rose) et 0,124 (qwerty uiop) ; des requêtes vraies sont à 0,107–0,109 (voiture, chien, plage, fleurs). Un τ_s de 0,10 n'aurait qu'une marge d'environ 0,01 sur cette bibliothèque, et marquerait weak presque toutes les requêtes vraies d'une bibliothèque de 3 455 photos (s₁ 0,085–0,096 pour chien, plage, fleurs, montagne).
4. **Texte dans l'image** : pour qwerty uiop, asdfghjkl et xyz 123, la meilleure photo est un PNG (capture d'écran probable). Ces s₁ élevés sont peut-être de vraies correspondances, pas du bruit.
5. **Négatives de 046 douteuses ici** : éléphant 0,114, astronaute 0,124, dinosaure 0,123, kangourou 0,133, tour Eiffel 0,133. Sans regarder les photos, impossible de dire si ce sont des négatives.
6. **Écart s₁ − s₁₀** : grand pour plusieurs requêtes absurdes (girafe rose 0,026, qwerty uiop 0,031, xyz 123 0,029, chameau 0,026), petit pour les requêtes vraies de la liste (≈ 0,005–0,015). Mais kangourou (0,032) et hélicoptère (0,023) aussi : une seule vraie photo ressemble à un hasard isolé. Piste non validée.

### Conséquences (non décidées)

- τ_s reste `046-provisoire-2026-12-11` ; **aucun changement dans `Sources/`**.
- Avant tout recalibrage : étiqueter les meilleures photos des requêtes douteuses (au minimum kangourou, tour Eiffel, éléphant, girafe rose, qwerty uiop).
- Pistes : seuil dépendant de la taille du corpus (calibré sur 3 455 / 12 374 / 81 102 photos), ou accepter un bandeau rare sur les grandes bibliothèques.

---

## M7 — Librairie_Amateur et critère relatif z₁ (2026-12-16)

### Conditions

- Code : `074c882` ; même test temporaire hors dépôt que M6, étendu à z₁ (tri complet du corpus par requête).
- Bibliothèque : `/Volumes/Photos/Photos/Librairie_Amateur` — 12 374 photos, **9 454 vecteurs** servis (76 %).
- Catalogue : nouvelle copie du catalogue de l'app, application fermée.
- Mêmes 28 requêtes que M6. Étiquettes ci-dessous (meilleure photo seulement).

### Scores

| Requête | s₁ | z₁ | s₁₀ | Meilleure photo |
|---------|----|----|-----|-----------------|
| chien | 0,1030 | 5,19 | 0,0875 | `2025/09/R0004501.JPG` |
| chat | 0,0881 | 4,98 | 0,0727 | `2025/05/R0000872.JPG` |
| plage | 0,1041 | 4,80 | 0,0902 | `2025/07/R0002968.JPG` |
| neige | 0,1103 | 4,21 | 0,1045 | `2026/01/R0005492.JPG` |
| voiture | 0,1095 | 4,83 | 0,0880 | `2026/07/R0008549.JPG` |
| bébé | 0,0993 | 5,73 | 0,0781 | `2025/04/R1-02319-0011.jpg` |
| gâteau d'anniversaire | 0,1036 | 5,59 | 0,0888 | `2025/07/R0003085.JPG` |
| montagne | 0,1132 | 5,87 | 0,0956 | `2026/08/R0009312.JPG` |
| coucher de soleil | 0,1169 | 4,46 | 0,1051 | `2026/07/R0008735.JPG` |
| repas au restaurant | 0,1212 | 4,78 | 0,1019 | `2025/08/R0004072.JPG` |
| fleurs | 0,0972 | 4,61 | 0,0847 | `2026/07/R0008686.JPG` |
| vélo | 0,1230 | 5,08 | 0,1015 | `2025/07/R0003487.JPG` |
| éléphant | 0,1063 | 6,59 | 0,0632 | `2025/09/R0004376.JPG` |
| hélicoptère | 0,0721 **weak** | 4,07 | 0,0610 | `2026/11/R0009872.JPG` |
| pyramide | 0,1018 | 4,82 | 0,0834 | `2026/08/R0009244.JPG` |
| astronaute | 0,0998 | 5,23 | 0,0678 | `2026/07/R0008791.JPG` |
| zxqv | 0,0849 **weak** | 3,96 | 0,0741 | `2025/05/R0001893.JPG` |
| girafe rose | 0,0868 | 5,87 | 0,0534 | `2026/07/R0008826.JPG` |
| asdfghjkl | 0,0794 **weak** | 3,99 | 0,0673 | `2025/08/R0003900.JPG` |
| qwerty uiop | 0,0548 **weak** | 4,00 | 0,0417 | `2026/01/R0005541.JPG` |
| licorne violette | 0,0866 | 6,85 | 0,0289 | `2026/08/R0009541.JPG` |
| sous-marin jaune | 0,0762 **weak** | 4,19 | 0,0645 | `2026/07/R0008529.JPG` |
| dinosaure | 0,0757 **weak** | 5,04 | 0,0574 | `2026/07/R0008801.JPG` |
| kangourou | 0,0861 | 5,43 | 0,0581 | `2026/07/R0008801.JPG` |
| pingouin | 0,0870 | 4,92 | 0,0680 | `2026/07/R0009115.JPG` |
| tour Eiffel | 0,1107 | 5,87 | 0,0691 | `2025/04/R1-02320-0039.jpg` |
| chameau dans le désert | 0,0741 **weak** | 6,10 | 0,0385 | `2026/07/R0008855.JPG` |
| xyz 123 | 0,0630 **weak** | 3,85 | 0,0501 | `2025/05/R0001892.JPG` |

### Étiquettes (Cyril, 2026-12-16, meilleure photo seulement)

| Requête | s₁ | z₁ | Meilleure photo | Verdict |
|---------|----|----|-----------------|---------|
| chat | 0,0881 | 4,98 | `2025/05/R0000872.JPG` | **positive** (un chat) |
| girafe rose | 0,0868 | 5,87 | `2026/07/R0008826.JPG` | **approchante** : peluche de flamant rose |
| licorne violette | 0,0866 | 6,85 | `2026/08/R0009541.JPG` | **approchante** : tag mural proche d'une licorne |
| zxqv | 0,0849 | 3,96 | `2025/05/R0001893.JPG` | **négative** : tag au texte « zenu » très stylisé (lecture de lettres, comme « Zou » en M6) |

Sur cette bibliothèque : positive étiquetée 0,0881, négative étiquetée 0,0849 — **écart 0,0032** ; les deux approchantes sont entre les deux.

### z₁ sur les trois bibliothèques (requêtes étiquetées)

| Bibliothèque | Positives étiquetées (z₁) | Négatives / approchantes étiquetées (z₁) | Séparation |
|--------------|---------------------------|-------------------------------------------|------------|
| TestMediaHubCulling, 3 455 (M2) | plage 3,23 ; neige 3,58 ; repas 3,76 ; fleurs 4,67 ; chat 6,20 | hélicoptère 3,91 ; éléphant 4,70 | **non** (plage, neige, repas < hélicoptère) |
| Librairie, 81 102 (M6) | plage 4,17 ; fleurs 5,10 ; chien 5,47 ; voiture 5,59 ; éléphant 6,52 ; tour Eiffel 6,71 ; kangourou 6,89 | zxqv 4,48 ; girafe rose 5,68 ; qwerty uiop 7,50 | **non** (plage < zxqv ; girafe rose et qwerty au-dessus de plusieurs positives) |
| Librairie_Amateur, 9 454 vecteurs | chat 4,98 | zxqv 3,96 ; girafe rose 5,87 ; licorne violette 6,85 | **non** (approchantes au-dessus de chat) |

Les requêtes absurdes ont souvent une moyenne μ très basse (chameau −0,057, licorne −0,050 sur Librairie_Amateur), ce qui **gonfle z₁** : chameau dans le désert 6,10 et licorne violette 6,85, plus haut que toutes les requêtes de la liste par défaut sur cette bibliothèque. **Le critère relatif z₁ est écarté**, comme C-Z en M3e, désormais sur deux bibliothèques étiquetées.

### Seuil selon la taille (requêtes étiquetées)

| Bibliothèque | Plus faible positive | Plus forte négative | Écart | Approchantes |
|--------------|----------------------|---------------------|-------|--------------|
| TestMediaHubCulling, 3 455 (M2) | 0,0984 (fleurs) | 0,0747 (hélicoptère) | 0,024 | — |
| Librairie_Amateur, 9 454 vecteurs | 0,0881 (chat) | 0,0849 (zxqv) | **0,003** | 0,0866 ; 0,0868 |
| Librairie, 81 102 (M6) | 0,1069 (voiture) | 0,0900 (zxqv) | 0,017 | 0,1066 (girafe rose) |

Un seuil dépendant de la taille passerait entre 0,085 et 0,088 sur Librairie_Amateur : marge de ±0,0015, plus petite que l'écart entre deux requêtes ordinaires. Les approchantes tombent dans cet intervalle ou à 0,0003 de la plus faible positive (Librairie). La relation à la taille n'est pas non plus monotone sur ces points (Librairie_Amateur plus basse que la bibliothèque de 3 455 photos), probablement à cause du contenu, pas seulement du nombre de photos.

### Décision (Cyril, 2026-12-16) : option C

Ni le seuil selon la taille ni le critère relatif z₁ ne séparent nettement les vraies requêtes des négatives sur les trois bibliothèques. **τ_s reste 0,085** (`calibrationRevision` inchangé, aucun changement dans `Sources/`). La limite est notée dans [spec.md](spec.md) (« Limite connue du seuil »).

---

## Limites

- Mesures partielles sur Librairie **non concluantes** pour τ_abs/τ_gap. M6 (2026-12-16) : s₁ seul, sans étiquettes ; montre que τ_s = 0,085 est trop bas sur 81 102 photos, sans fixer de nouvelle valeur.
- Tests unitaires par défaut **ne** remplacent pas M2–M4.
- Mac 8 Gio : hors périmètre sauf si l’utilisateur demande une passe dédiée.