# Étape 1 — qualité sur Crossmodal-3600

Ce dossier n'est pas une cible du paquet. Il ne fait pas partie de l'application.

| Fichier | Rôle |
|---|---|
| `evaluer.py` | Préparation et mesure. Float32, processeurs officiels, sans conversion. |
| `requirements.txt` | Dépendances. Transformers est figé à 4.56.2. |
| `resultats.json` | Mesures du passage corrigé, intervalles, requêtes exploratoires. |
| `rangs.npz` | Rangs par légende, pour refaire les intervalles sans les vecteurs. |
| `environnement.txt` | Machine et gel Python de l'exécution. |
| `inventaire.json` | Tailles du dossier de travail, hors dépôt. |

Le compte rendu est dans [../06-preuve-de-concept.md](../06-preuve-de-concept.md), section 12.

Les poids, les images, l'environnement Python, les vecteurs et les planches-contact restent hors du dépôt :

`/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1`

Les planches sont dans `planches/` de ce dossier. Elles contiennent des images CC BY 2.0. Elles ne sont pas versionnées.

## Commandes

Depuis la racine du dépôt. Le dossier de travail est créé sur le volume Photos, à côté des outils, pas dans une photothèque.

```bash
TRAVAIL=/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1
export PIP_CACHE_DIR=/Volumes/Photos/_DevTools/_poc-recherche-semantique/pip-cache
export TMPDIR=/Volumes/Photos/_DevTools/_poc-recherche-semantique/tmp
export HF_HUB_DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 HF_HUB_DISABLE_XET=1
export HF_HUB_ENABLE_HF_TRANSFER=0 TOKENIZERS_PARALLELISM=false

python3 -m venv "$TRAVAIL/venv"
"$TRAVAIL/venv/bin/pip" install -r docs/05-recherche-semantique/etape-1/requirements.txt

"$TRAVAIL/venv/bin/python" docs/05-recherche-semantique/etape-1/evaluer.py preparer \
  --travail "$TRAVAIL" \
  --sortie docs/05-recherche-semantique/etape-1

export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_DATASETS_OFFLINE=1
"$TRAVAIL/venv/bin/python" docs/05-recherche-semantique/etape-1/evaluer.py mesurer \
  --travail "$TRAVAIL" \
  --sortie docs/05-recherche-semantique/etape-1
```

`mesurer` refuse les connexions IP. Les vecteurs déjà écrits sont repris. Changer la stratégie de texte invalide les vecteurs de texte, pas ceux des images.

## Ce que le script fige

- Corpus : commit `ad44c380`, légendes humaines du champ `caption`, 3 600 images.
- SigLIP 2 : révision `3f9f96cb90da5dbc758b01813f2f6f1aee24c1ab`, bilinéaire, minuscules par l'appelant, fin de séquence répétée jusqu'à 64, sans masque.
- mSigLIP : révision `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6`, bicubique, tokenizer qui met en minuscules et retire la ponctuation, masque du processeur.
- Rappel : une légende, une image source. Intervalle par rééchantillonnage des images, graine 20261208, 10 000 tirages.
