# Fidélité corpus — mSigLIP Core ML (3 600 images, toutes légendes fr/en)

```bash
export PYTHONUNBUFFERED=1 HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_DATASETS_OFFLINE=1
# Jetons (une fois) :
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1/venv/bin/python \
  docs/05-recherche-semantique/etape-2/preparer-corpus-texte.py
# Bilan (reprise via fichiers dans fidelite-corpus/) :
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python \
  docs/05-recherche-semantique/etape-2/fidelite-corpus-msiglip.py
```

**Masque** : [masque-attention-msiglip.md](masque-attention-msiglip.md) — référence étape 1 **non remise en cause**.

**Unités Core ML** : `CPU_ONLY`. **Cache** : `/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/fidelite-corpus/`.

## Critères (figés dans `fidelite-corpus/criteres.json`)

Cosinus ≥ 0,99 et recouvrement top‑10 ≥ 90 % (étude) ; égalités classement : indice d’image croissant ; ex æquo rappel : seuil 0,001 ; bootstrap 10 000 / graine 20261208 / apparié par image.

## Rappel@k (global, vs `resultats.json` étape 1)

| Variante | fr @1 / @5 / @10 | en @1 / @5 / @10 |
|----------|------------------|------------------|
| **Référence** (vecteurs étape 1) | 0,642 / 0,863 / **0,918** | 0,520 / 0,773 / **0,849** |
| Image FP16 + texte FP16 | 0,644 / 0,865 / 0,919 | 0,520 / 0,774 / 0,850 |
| Image FP32 + texte FP16 | 0,641 / 0,863 / 0,918 | 0,519 / 0,773 / 0,849 |
| Image FP32 + texte FP32 (**contrôle**) | **identique référence** | **identique référence** |

Écarts (variante − référence, voir `ecarts_rappel_explicites`) : FP16+FP16 @10 fr **+9** succès ; FP32+FP16 @10 fr **−1** ; FP32+FP32 **0**. Bootstrap @10 fr FP16+FP16 : **+0,00106** (IC95 [−0,0007 ; +0,0029]). **Recouvrement top‑10 moyen** : FP16+FP16 ≈ **95,2 %** ; FP32+FP16 ≈ **99,3 %** ; FP32+FP32 = **100 %**.

**Sorties non finies** : 0 sur tous les encodages.

## Ressources mesurées

| Paquet | Taille (Mo) | Encodage corpus (s) | maxrss pic processus* (Go) |
|--------|------------:|--------------------:|------------:|
| Image FP16 | 185 | 3 600 img → 62 | ~3,3 |
| Image FP32 | 370 | 3 600 img → 115 | ~3,7 |
| Texte FP16 | 556 | 15 762 leg. → 66 | ~4,0 |
| Texte FP32 | 1 111 | 15 762 leg. → 132 | ~5,1 |

\*Un seul processus ; pics **cumulatifs**, pas mémoire isolée par encodeur.

Débit indicatif (CPU_ONLY) : ~58 img/s (FP16), ~31 img/s (FP32), ~240 légendes/s (texte FP16).

## Recommandation provisoire

- **Qualité maximale** : **image FP32 + texte FP32** — rappel et top‑10 **identiques** à l’étape 1 (~1,48 Go de paquets).
- **Compromis** : **image FP32 + texte FP16** — rappel quasi identique, top‑10 ~99 %, texte 2× plus léger que FP32.
- **Budget** : **FP16 + FP16** — acceptable si ~95 % de recouvrement top‑10 suffit ; légère redistribution du rappel (non dominante au bootstrap).

`conversion_validee`: **true** pour le contrôle **FP32+FP32** sur corpus ; `integration_produit_validee`: **false**.

Détail : `fidelite-corpus-msiglip.json` ; audit : `fiabilite-corpus-audit.py`.

## Fiabilisation (audit sans ré-encodage)

**Convention** : ecart = rappel_variante - rappel_reference (positif = variante meilleure)

### FP16+FP16 — rappel@10 français (comptage exact)

| | Succès | Dénominateur | Rappel |
|---|--:|--:|--:|
| Référence | 7861 | 8562 | 0.918127 |
| Variante | 7870 | 8562 | 0.919178 |

**Écart (variante − référence)** : **+9** succès, **+0.001051** en proportion.
(L’ancien signe inversé venait de `référence − variante` dans le bootstrap.)

### Mémoire maxrss

Chaque maxrss est le pic RSS cumulatif du processus après la phase d'encodage (modèles Core ML chargés successivement, mémoire non libérée agressivement). Ce n'est PAS une mesure isolée par encodeur ni la mémoire « propre » d'un paquet seul.

### Investigation score minimal (`investigation-score-minimal.py`)

**Correction** : aucun score **&lt; −1** sur le corpus FR. Minimum global matmul ≈ **−0,301** (FP16+FP16) ; ancienne formule « sous −1 » était **incorrecte**.

**Paire au minimum global** (identique requête/image pour tous les jeux, index de bloc vérifié) :

| Champ | Valeur |
|--------|--------|
| Requête (index) | **3853** |
| Image (index) | **2465** |
| `image_id` | `bf006040ed06258b` |
| Image positive de la requête | **1606** (autre paire) |
| Texte | *Vue sur le chateau et le pond illuminés dans la ville de Budapest la nuit* |

| Mesure | Valeur (référence ; autres jeux dans `investigation_score_minimal`) |
|--------|--------|
| Types | `float32` / `float32` |
| Norme texte / image | ≈ **1,000** / **1,000** |
| Somme explicite float64 | **−0,2985038297988972** |
| Cosinus (somme / normes) | **−0,29850383946440895** |
| `matmul` (ligne) | **−0,29850382979889717** (Δ vs somme **5,6×10⁻¹⁷**) |
| `np.dot` | **−0,2985038297988973** |

Classements **FP32+FP32** : `calculer_rangs` (matmul par blocs) = rangs par **`np.dot` ligne à ligne** sur **8562/8562** requêtes.

### Avertissements NumPy (scores)

Quatre `RuntimeWarning` `matmul` par bloc, **y compris référence**. **Non déclarés inoffensifs** (`inoffensifs: false`). Cause non isolée ; scores finis et min global ∈ [−1, 1].

### Verdict

- **Fidélité conversion (corpus)** : FP32+FP32 identique référence ; candidats **FP16+FP16** et **FP32+FP16** jusqu’aux mesures natives.
- **Intégration produit** : **non validée**.
