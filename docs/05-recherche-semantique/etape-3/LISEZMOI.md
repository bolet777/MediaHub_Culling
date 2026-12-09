# Étape 3 — contrôle Core ML natif (Swift, CPU)

Prototype **isolé** : aucune cible MediaHub, aucun changement d’application. Réutilise les `.mlpackage` et tenseurs de l’étape 2 **sans reconversion**.

## Objectif

Charger les encodeurs avec les API Core ML (Swift), lire les tenseurs préparés en Python (`pixel_values`, `input_ids` seul pour le texte), comparer sorties **brutes** et **normalisées** aux références `coremltools` CPU des **mêmes** paquets et précisions.

Précisions **candidates** (pas de choix définitif ici) :

- FP16 image + FP16 texte
- FP32 image + FP16 texte

## Chemins

| Élément | Chemin |
|--------|--------|
| POC étape 3 | `/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3` |
| Données + références | `…/etape-3/donnees/` |
| Swift | `…/etape-3/ControleCoreMLNatif.swift` |
| Script agrégé | `…/etape-3/executer-controle-natif.sh` |
| Préparation refs | `docs/05-recherche-semantique/etape-3/preparer-references-swift.py` |

## 1. Références Python (une fois)

```bash
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python \
  /Volumes/Photos/_DevTools/MediaHub_Culling/docs/05-recherche-semantique/etape-3/preparer-references-swift.py
```

Écrit `donnees/manifeste.json`, binaires d’entrée et `ref-*-{brut,norm}.bin` pour phrase et lot 32.

## 2. Compilation Swift

```bash
swiftc -O /Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/ControleCoreMLNatif.swift \
  -o /Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/ControleCoreMLNatif
```

## 3. Fidélité (exemple, CPU seul)

```bash
BIN=/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/ControleCoreMLNatif
D=/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/donnees
M=/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2

$BIN --mode fidelite --encodeur texte --precision fp16 --lot phrase \
  --donnees "$D" --modele "$M/controle-texte/texte-fp16.mlpackage" \
  --sortie /tmp/fidelite-texte-phrase.json
```

Lots : `--lot phrase` ou `--lot lot32`. Image : `--encodeur image` + `--precision fp16|fp32`.

Compilation optionnelle (mesure `compilation_ms` + chargement `.mlmodelc`) :

```bash
$BIN … --compile-dir /tmp/mlcompile-texte-fp16
```

## 4. Processus séparés par encodeur

```bash
chmod +x /Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/executer-controle-natif.sh
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/executer-controle-natif.sh
```

`COMPILER=1 ./executer-controle-natif.sh` inclut l’étape `coremlcompiler`.

Métriques dans chaque JSON : `chargement_ms`, `premiere_inference_ms`, `inferences_suivantes_ms`, empreinte `phys_footprint` (courant) et `pic_processus_octets` (`getrusage`).

## Prétraitement image Swift (étape 3c)

- Chaîne Python : [chaine-pretraitement-image-msiglip.md](chaine-pretraitement-image-msiglip.md)
- Critères : [criteres-pretraitement-image.md](criteres-pretraitement-image.md)
- Résultats : [resultats-pretraitement-image.md](resultats-pretraitement-image.md)
- Paquet : `…/etape-3/pretraitement-image-msiglip/` (`PreprocesseurMSigLIP.swift`, binaire `ControlePretraitementImage`)
- Données : `…/etape-3/donnees-image/` (refs + fixtures synthétiques)
- JSON : `…/etape-3/resultats-image/`

```bash
chmod +x docs/05-recherche-semantique/etape-3/executer-controle-pretraitement-image.sh
/Volumes/Photos/_DevTools/MediaHub_Culling/docs/05-recherche-semantique/etape-3/executer-controle-pretraitement-image.sh
```

Références Python (une fois) :

```bash
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1/venv/bin/python \
  docs/05-recherche-semantique/etape-3/preparer-references-image-swift.py
```

## Hors périmètre (cette étape)

- Intégration MediaHub, indexation persistante, UI
- Modification des scripts étape 2 existants (sauf ce fichier neuf)
- Choix définitif de précision

## Limites connues

- Références = `coremltools` sur CPU, pas PyTorch direct : l’écart Swift mesure l’alignement **runtime Core ML natif vs coremltools**, pas la conversion elle-même (déjà traitée étape 2).
- `phys_footprint` et pic `ru_maxrss` sont des indicateurs processus ; pas d’isolation GPU (CPU only).
- Chargement direct `.mlpackage` vs `.mlmodelc` peut différer ; utiliser `--compile-dir` pour comparer.

Sans `--compile-dir`, le binaire appelle `MLModel.compileModel(at:)` (durée dans `compilation_ms`) puis charge le `.mlmodelc` temporaire — obligatoire pour l’API Swift native.

Les embeddings **float16** en sortie doivent être décodés en `Float16` avant comparaison (voir correctif dans `ControleCoreMLNatif.swift`).

Résultats exécutés : [resultats-controle-natif.md](resultats-controle-natif.md) et `…/etape-3/resultats/synthese-controle-natif.json`.

## Tokenizer Swift (étape 3b)

- Chaîne : [chaine-tokenizer-msiglip.md](chaine-tokenizer-msiglip.md)
- Choix technique : [choix-tokenizer-swift.md](choix-tokenizer-swift.md)
- Résultats : [resultats-controle-tokenizer.md](resultats-controle-tokenizer.md)
- Lanceur : `/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/executer-controle-tokenizer.sh`