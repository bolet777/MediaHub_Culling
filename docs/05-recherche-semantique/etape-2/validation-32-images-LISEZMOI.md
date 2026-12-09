# Validation 32 images — encodeur image mSigLIP

```bash
export PYTHONUNBUFFERED=1 HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_DATASETS_OFFLINE=1
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python \
  docs/05-recherche-semantique/etape-2/validation-32-images.py
```

## Règle (32 images)

indices = round(i * 3599 / 31), i = 0..31, sur l'ordre de corpus/ids.json (étape 1).

## Résumé FP16 vs FP32 (cosinus vs PyTorch, même tenseur)

| | Moyenne | Médiane | Min | Sous 0,99 | Non finis |
|---|---:|---:|---:|---:|---:|
| FP16 | 0.99828 | 0.99843 | 0.99689 | 0 | 0 |
| FP32 | 1.00000 | 1.00000 | 1.00000 | 0 | 0 |

## Recommandation provisoire

Provisoire : préférer compute_precision=FLOAT32 pour l'encodeur image sur ce lot (cosinus min 0.999999999995 vs 0.996894, moyenne 0.999999999998 vs 0.998277, sous 0,99 : 0 vs 0 images). FP16 tient le seuil ici mais avec écart vectoriel net (~0,01 en abs max typique). Coût taille/latence non mesuré. Ne valide pas MediaHub ni le corpus complet.

## Constantes / diagnostic linear

- Audit MIL : voir `audit_constantes` dans `validation-32-images.json`.
- Les avertissements `linear_72` au repli : **opération identifiée**, **cause numérique inconnue**.
- Lecture uniforme de `weight.bin` : **non utilisée comme preuve** d'absence de non-finis.

Détail JSON : `validation-32-images.json`
