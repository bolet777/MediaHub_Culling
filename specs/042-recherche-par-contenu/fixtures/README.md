# Fixtures slice 042

## `tokenizer-golden.json`

Phrases FR/EN et `input_ids` attendus (64 entiers) pour la porte tokenizer T008. Texte seul, pas de poids.

Régénération (nécessite le POC local `/Volumes/Photos/_DevTools/_poc-recherche-semantique/` avec le modèle étape 1 et le venv Python) :

```bash
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1/venv/bin/python \
  docs/05-recherche-semantique/etape-3/preparer-references-tokenizer.py
```

Le script met aussi à jour les binaires de référence sous `_poc-recherche-semantique/etape-3/donnees-tokenizer/`.

Tests opt-in avec le vrai paquet : `MEDIAHUB_SEMANTIC_MODEL_ROOT` pointe sur un dossier avec manifestes image + texte et `tokenizer/tokenizer.json` (+ `tokenizer_config.json`).

## `content-search-ranks-32-reference.json`

Ordres de classement attendus pour deux requêtes sur le lot 32 de `validation-32-images.json`, avec vecteurs image Core ML FP16 de référence (`etape-3/donnees/ref-lot32-image_fp16-norm.bin`) et texte FP16 Python. Régénération (venv étape 1 + 2) : voir l’historique du dépôt ou rejouer la même chaîne que `ContentSearchRealModelOptInTests`.