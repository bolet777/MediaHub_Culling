# Chaîne tokenizer mSigLIP (révision `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6`)

Référence exécutée : `evaluer.preparer_identifiants` + `SiglipProcessor` / `SiglipTokenizer` (étape 1), **sans** `minuscules_avant`, **sans** masque à l’inférence.

## Fichiers locaux

| Fichier | Rôle |
|---------|------|
| `etape-1/modeles/msiglip/spiece.model` | Vocabulaire SentencePiece (250 100 pièces) |
| `tokenizer_config.json` | `SiglipTokenizer`, `do_lower_case: true`, `model_max_length: 64`, pad/eos `</s>` (id 1) |
| `tokenizer.json` | Pipeline Hugging Face `tokenizers` (équivalent numérique au slow tokenizer) |

## Étapes (ordre réel)

1. **Pas** de `text.lower()` côté appelant (`minuscules_avant: false`).
2. **Normalisation** (dans `tokenizer.json` / `SiglipTokenizer.canonicalize_text` + casse) :
   - mise en minuscules (regex préservant les jetons spéciaux ajoutés) ;
   - suppression de la ponctuation ASCII via `string.punctuation` / regex équivalente ;
   - espaces multiples → un espace ;
   - `strip` des bords ;
   - `Precompiled` charsmap (SentencePiece) dans `tokenizer.json`.
3. **Pré-découpage** : Metaspace `▁`, `prepend_scheme: always`, `split: true`.
4. **Modèle** : Unigram SentencePiece avec `add_dummy_prefix: false` ; encodage via préfixe `<unk>` puis retrait des 4 premières pièces (équivalent `_tokenize` dans `tokenization_siglip.py`).
5. **Post-traitement** : ajout de `</s>` (id **1**) en fin de séquence (`TemplateProcessing` single).
6. **Troncature** : à **64** jetons (`truncation=True`, `max_length=64`) — la position 64 reste le dernier jeton conservé (souvent `</s>` ou contenu tronqué).
7. **Remplissage** : `padding=max_length` avec **pad = eos = 1** (`</s>`). Toute la queue est donc remplie de `1`.
8. **Contrôle étape 1** : `input_ids[:, -1] == eos_token_id` (toujours `1`).

## Ce que le modèle reçoit

- Tensor `input_ids` shape `[batch, 64]`, int32.
- **Pas** de `attention_mask` sur le chemin référence Core ML / étape 1.

## Écart `tokenizer.json` vs `SiglipTokenizer` (slow)

La regex de ponctuation dans `tokenizer.json` ne retire pas **`/`**, **`<`**, **`>`**, présents dans `string.punctuation` Python. Une seule légende anglais du corpus (index 6021) en dépend. Le prototype Swift applique ce retrait **avant** `encode` pour coller à l’étape 1.

## Unicode

- Pas de normalisation NFC/NFD explicite dans le code SigLIP : les accents précomposés et décomposés suivent SentencePiece + charsmap (vérifié par cas cibles).