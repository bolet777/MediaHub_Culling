# Contrôle encodeur texte mSigLIP

```bash
export PYTHONUNBUFFERED=1 HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_DATASETS_OFFLINE=1
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python docs/05-recherche-semantique/etape-2/controle-texte-msiglip.py
```

Jetons : `/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1/venv/bin/python preparer-entrees-texte.py` (appelé automatiquement).

## Phrase française ("Ça, c'est l'été ; non ?")

- FP32 cosinus (normalisé) : 1.000000
- Avant normalisation : err. max 4.768e-06

## Lot 32 (FP32 vs FP16, cosinus après normalisation vs PyTorch)

| | Moyenne | Médiane | Min | Sous 0,99 |
|---|---:|---:|---:|---:|
| FP32 | 1.000000 | 1.000000 | 1.000000 | 0 |
| FP16 | 0.999970 | 0.999971 | 0.999946 | 0 |

Provisoire : FP16 acceptable sur ce lot (tous ≥ 0,99), FP32 reste la référence numérique.

JSON : `controle-texte-msiglip.json`
