# Quickstart : validation recette image v2

## 1. Mesures Release (opt-in, lecture seule)

```bash
cd /Volumes/Photos/_DevTools/MediaHub_Culling

export MEDIAHUB_IMAGE_RECIPE_V2_MEASURES=1
export MEDIAHUB_REAL_LIBRARY_ROOT=/Users/cyril/Pictures/TestMediaHubCulling
export MEDIAHUB_SEMANTIC_MODEL_ROOT=.build/culling-042-paquet-demo

swift test -c release --filter ImageRecipeV2MeasuresOptInTests
```

**Sortie** : [measures.md](measures.md) ; log `.build/image-recipe-v2-measures-release.log`

**Attendu** : empreinte dossier photos inchangée (test assert).

Sans ces trois variables, le test est sauté. Les tests par défaut utilisent des doubles : ils ne chargent ni le modèle ni les photos réelles (FR-010).

Pour nommer la photo du minimum M4 (lecture seule, même empreinte) :

```bash
export MEDIAHUB_IMAGE_RECIPE_V2_M4_NAMES=1
swift test -c release --filter testM4NamesTheMinimumOptIn
```

Sortie : `.build/image-recipe-v2-m4-argmin.txt`.

## 2. Après implémentation — invariance unitaire

```bash
swift test --filter ImageRecipeV2OrientationTests
```

## 3. Non-service v1 (mutation)

```bash
swift test --filter SemanticIndexServeV2Tests
```

## 4. Application

```bash
./Scripts/run-app.sh
```

Suivre [checklists/essai-manuel.md](checklists/essai-manuel.md).

## Références

- [contracts/](contracts/)
- [measures.md](measures.md)