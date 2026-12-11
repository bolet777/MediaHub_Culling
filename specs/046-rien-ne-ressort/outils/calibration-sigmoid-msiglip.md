# Calibration sigmoïde mSigLIP (slice 046, outillage)

**Hors application** — constantes figées pour mesures opt-in seulement.

## Checkpoint

| Champ | Valeur |
|--------|--------|
| Modèle Hugging Face | `google/siglip-base-patch16-256-multilingual` |
| Révision Git | `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6` |
| Espace Culling v2 | `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768` |

## Constantes `logit_scale` / `logit_bias`

Obtenues **hors ligne** en chargeant les poids PyTorch du checkpoint ci-dessus (venv POC étape 1, script `evaluer.py`, sortie archivée dans le dépôt) :

| Paramètre | Valeur float64 |
|-----------|----------------|
| `logit_scale` | `4.709494113922119` |
| `logit_bias` | `-12.885268211364746` |

Référence canonique : `docs/05-recherche-semantique/etape-1/resultats.json` → `modeles.msiglip.echelles_non_utilisees_pour_le_rang`.

## Formule (règle C-S)

Cosinus `s` = produit scalaire image·texte après normalisation L2 (identique à `RankedEntry.score` / `ExactScan`).

```
logit(s) = exp(logit_scale) × s + logit_bias
p(s)     = 1 / (1 + exp(-logit(s)))
```

L’étape 1 note que le **classement** par cosinus est le même qu’avec cette sigmoïde (transformation monotone à échelle positive). Notre export Core ML ne publie pas `p` : seul l’outillage calcule `p₁` pour comparer des seuils τ_p.

## Code outillage

`Tests/Support/MSigLIPSigmoidCalibration.swift` — non lié à l’application.

## Correspondance production (provisoire 2026-12-11)

L’app utilise **τ_s** sur le cosinus (`ContentWeakMatchPolicy.absoluteBestScoreThreshold` = **0,085**), pas `logit_scale`/`logit_bias`. Sur cet échantillon, τ_s ≈ 0,085 correspond à **p₁ ≈ 0,03** (seuil conservateur entre négatifs et positifs — voir [measures.md](../measures.md) M4).