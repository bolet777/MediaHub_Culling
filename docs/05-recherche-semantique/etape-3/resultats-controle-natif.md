# Résultats — contrôle Core ML natif (étape 3)

Exécution locale : `executer-controle-natif.sh` (CPU seul, tenseurs Python, paquets étape 2 inchangés).

## Fidélité Swift vs références `coremltools` CPU

| Scénario | Brut cos | Norm cos | err_max brut |
|----------|----------|----------|--------------|
| image FP16 phrase | 1.0 | 1.0 | 0 |
| image FP16 lot32 | 1.0 | 1.0 | 0 |
| image FP32 phrase | 1.0 | 1.0 | 0 |
| image FP32 lot32 | 1.0 | 1.0 | 0 |
| texte FP16 phrase | 1.0 | 1.0 | 0 |
| texte FP16 lot32 | 1.0 | 1.0 | 0 |

Les sorties **float16** doivent être lues en `Float16` puis converties ; une lecture directe en `float32` fausse complètement la comparaison.

**Choix de précision produit** : non tranché ici. Les couples candidats restent FP16+FP16 et FP32 image + FP16 texte (qualité corpus toujours jugée côté étape 2).

## Latence / mémoire (indicatif, une machine)

Détail par fichier : `/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/resultats/*.json` et `synthese-controle-natif.json`.

- Chaque invocation du binaire = **processus neuf** (chargement modèle isolé).
- `compilation_ms` : `MLModel.compileModel(at:)` avant chargement (requis pour `.mlpackage` hors Xcode).
- Empreinte : `phys_footprint` (courant) ; pic : `ru_maxrss`.

## Limites

- Référence = runtime **coremltools** sur CPU, pas PyTorch.
- Pas de tokenizer ni prétraitement Swift — entrées uniquement depuis `donnees/*.bin`.
- Pas de corpus complet ni score de rappel dans cette étape.