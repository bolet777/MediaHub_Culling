# mSigLIP — masque d’attention : intention, tokenizer, inférence réelle

Date : 2026-12-08. Corpus et vecteurs : étape 1 (`/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1`).

## Synthèse

| Niveau | Comportement |
|--------|----------------|
| **Stratégie enregistrée** | `passer_masque: true` dans `textes-*.strategie.json` et `resultats.json` |
| **Sortie `AutoProcessor` (texte)** | **`attention_mask` absent** — seul `input_ids` (longueur 64) |
| **`vers_texte(..., passer_masque=True)`** | N’ajoute le masque que si `"attention_mask" in entrees` → **jamais** pour mSigLIP |
| **Inférence réelle étape 1** | `get_text_features(input_ids=…)` **sans** `attention_mask` |
| **Vecteurs `textes-fr.npy` / `textes-en.npy`** | Produits par ce chemin ; **non invalidés** |

La formulation « masque du processeur » (LISEZMOI étape 1, commentaire dans `evaluer.py`) décrit l’**intention** (transmettre le masque lorsqu’il est présent dans le batch du processeur), pas le fait que le `SiglipProcessor` expose un masque sur la branche texte.

## Code exécuté (étape 1)

```481:514:docs/05-recherche-semantique/etape-1/evaluer.py
def preparer_identifiants(processeur, textes: list[str], eos_collant: bool, minuscules_avant: bool = False):
    ...
    entrees = processeur(
        text=textes,
        padding="max_length",
        truncation=True,
        max_length=LONGUEUR_TEXTE,
        return_tensors="pt",
    )
    ...
    return entrees


def vers_texte(entrees, appareil, passer_masque: bool) -> dict:
    ...
    paquet = {"input_ids": entrees["input_ids"].to(appareil)}
    if passer_masque and "attention_mask" in entrees:
        paquet["attention_mask"] = entrees["attention_mask"].to(appareil)
    return paquet
```

`encoder_textes` / `encoder_lot_texte` : `preparer_identifiants` → `vers_texte(..., strategie["passer_masque"])` → `get_text_features(**paquet)`.

## Masque du tokenizer (traçabilité)

Le **jetoniseur seul** (`SiglipTokenizer`, `return_attention_mask=True`) produit un masque 0/1 (padding visuel après le premier `eos` / `pad` id 1). Exemple « un vélo » : masque `[1,1,1,1,0,0,…]` avec `input_ids` `[335, 43355, 268, 1, 1, 1, …]`.

Ce masque **n’est pas** celui utilisé pour les vecteurs de référence.

## Preuve numérique (venv étape 1, révision `8952a4ea…`)

Sur des textes courts, `get_text_features` **avec** masque tokenizer ≠ **sans** masque (chemin étape 1) :

| Texte | ‖v_sans − v_avec‖_∞ (après L2) |
|-------|-------------------------------:|
| Première légende fr du corpus | 0,137 |
| `un vélo` | 0,111 |
| `d'un` | 0,096 |
| `mot `×200 (tronqué) | **0,0** |

Concordance vecteur recalculé (sans masque) vs `textes-fr.npy[0]` : cosinus **1,0**, écart absolu max **≈ 4,2×10⁻⁷**.

**Conclusion :** pas de contradiction interne à l’étape 1. Le contrôle texte étape 2 (graphe Core ML `input_ids` seul) **reproduit la référence** ; stocker un `attention_mask` à côté sert à la traçabilité, pas à l’inférence de référence.

## Étape 2 (Core ML)

Paquets texte : entrée **`input_ids` uniquement**, alignés sur l’étape 1. Ne pas brancher le masque tokenizer sur le modèle sans **changer** la définition de la référence (et dégrader le rappel sur textes courts).