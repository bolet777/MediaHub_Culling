# Résultats — tokenizer mSigLIP Swift

Référence : `evaluer.preparer_identifiants` (venv étape 1, révision `8952a4ea…`).
Implémentation : `swift-transformers` 1.4.0 + `tokenizer.json` local, alias `T5Tokenizer` → Unigram, règles de pad/troncature alignées étape 1.

## Égalité exacte `input_ids`

| Jeu | n | Égalité |
|-----|---|---------|
| lot32 | 32 | oui |
| cibles (12 cas) | 12 | oui |
| corpus FR | 8562 | oui |
| corpus EN | 7200 | oui |

## Chaîne texte → Core ML (5 échantillons, `texte-fp16`, CPU)

Cosinus brut / normalisé ≈ **1,0** vs références `coremltools` préparées avec les mêmes `input_ids`.

## Dépendances (SPM, hors dépôt app)

- [huggingface/swift-transformers](https://github.com/huggingface/swift-transformers) **1.4.0** — Apache-2.0
- Transitives résolues localement dans `tokenizer-msiglip/.build/checkouts/` : swift-huggingface, swift-jinja, swift-collections, swift-crypto, yyjson, EventSource, swift-asn1 (licences Apache / MIT selon dépôt).

## Limites

- Shim documenté : retrait de `/`, `<`, `>` avant `encode` (écart `tokenizer.json` vs `string.punctuation` Python) — **1** légende EN sans cela.
- `SiglipTokenizer` non enregistré dans swift-transformers ; chargement via `T5Tokenizer` + pipeline Unigram du fichier local.
- Première `swift build` télécharge les paquets GitHub (documenté dans `choix-tokenizer-swift.md`).
- Préparation références Python : **venv étape 1** (tokenizer) ; refs Core ML échantillon : **venv étape 2**.

## Reproduire

```bash
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/executer-controle-tokenizer.sh
```

Résultat : `…/etape-3/resultats-tokenizer/controle-tokenizer-msiglip.json`.