# Choix d’implémentation Swift — tokenizer mSigLIP

| Option | Fidélité attendue | macOS / SwiftPM | Local | Licence | Complexité |
|--------|-------------------|-----------------|---------|---------|------------|
| **swift-transformers 1.4.0** + `tokenizer.json` local | Démo par égalité `tokenizers` ≡ `SiglipTokenizer` (vérifié en Python sur phrase, lot 32, longueur max) | macOS 13+, SPM ; dépendances Hub/Jinja/Collections | Oui (dossier modèle déjà sur disque) | Apache-2.0 (paquet) + deps à lire dans le manifeste résolu | **Faible** : charger dossier, `encode` + pad manuel à 64 |
| SentencePiece C++ natif + réimpl. règles SigLIP | Haute si calqué sur `tokenization_siglip.py` | Bridging + binaire `libsentencepiece` (non fourni sans install) | `spiece.model` local | Apache-2.0 (SentencePiece) | Moyenne–élevée |
| Tokenizer « à la main » (regex + SPM) | Risque d’écart sur charsmap / unk-prefix | Aucune dep | Oui | N/A | **Élevée**, déconseillé |

**Choix retenu** : **swift-transformers** 1.4.0, chargement **hors ligne** depuis
`/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1/modeles/msiglip/`.

Téléchargement SPM (première construction uniquement) : dépôt officiel
https://github.com/huggingface/swift-transformers (étiquette 1.4.0) et dépendances transitivement résolues.

**Non retenu pour mSigLIP** : `GemmaTokenizer` / BPE SigLIP 2 (autre modèle).