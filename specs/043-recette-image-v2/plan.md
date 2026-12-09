# Plan d’implémentation : Recette d’image v2

**Branch** : `043-recette-image-v2`  
**Spec** : [spec.md](spec.md)  
**Date** : 2026-12-09

## Résumé technique

Introduire `MSigLIPImagePreprocessor` v2 (ou équivalent nommé) : décodage **avec** transform EXIF via vignette ImageIO ou chemin validé par M2, puis bicubique 256 et normalisation identiques en formule. Enregistrer `SemanticVectorSpace.msiglipImageFP16V2` (nouvel `id`, nouveau `preprocessRecipe`, même `modelBundleFingerprint` image v1). Brancher `CoreMLSemanticImageEncoder` et manifeste **texte** (`pairedImageVectorSpaceID`). Adapter compteurs UI Contenu pour exclure v1 du « analysé » v2. Aucun changement des poids `.mlmodelc` image.

## Contexte technique

| Élément | Choix |
|---------|--------|
| Langage / UI | Swift, SwiftUI + AppKit (inchangé) |
| Décodage | ImageIO (`CGImageSourceCreateThumbnailAtIndex` + options transform — voir [research.md](research.md)) |
| Resize | `PillowBicubicResize` (formule inchangée) |
| ML | Core ML FP16, `cpuOnly` |
| Stockage | SQLite `ai_` existant, nouveau `vector_space_id` |
| Tests | Doubles mock par défaut ; `ImageRecipeV2MeasuresOptInTests` + mutations opt-in |

**Dépendances** : 041 (index, serve rule), 042 (UI Contenu, import paquet), manifeste texte couplé.

## Vérification constitution

| Principe | Conformité |
|----------|------------|
| I — Résultat visible | Recherche meilleure sur portraits + analyse plus rapide + signal réanalyse |
| III — Originaux intacts | Lecture seule photos ; écriture `ai_` seulement |
| IV — Données non confondues | Espace v1 jamais servi comme v2 |
| V — Essais | Mock par défaut ; mesures opt-in ; mutations sur copie pour « servir v1 » |
| VI — Accord photos réelles | Mesures 043 avec empreinte dossier ; pas d’écriture dans TestMediaHubCulling |

Aucun amendement constitutionnel requis.

## Structure des changements (implémentation future)

```
Sources/CullingMedia/
  MSigLIPImagePreprocessorV2.swift   (nouveau ou évolution nommée)
  SemanticVectorSpace+ImageV2.swift   (espace v2)
  CoreMLSemanticImageEncoder.swift    (sélection recette)
Sources/CullingCore/
  SemanticIndex.swift                 (espace actif, compteurs — si nécessaire)
Sources/MediaHubCulling/
  AppModel+ContentSearch*.swift       (couverture v2, textes)
outils/ajouter-manifeste-texte.py     (paired v2)
Tests/
  ImageRecipeV2*.swift                (invariance, non-service v1)
specs/043-recette-image-v2/outils/    (mesures, scripts)
```

## Phases

1. **Mesures** (fait dans cette passe) → [measures.md](measures.md), porte T001 [tasks.md](tasks.md).
2. **Fondation espace v2** — enregistrement `ai_vector_space`, constante Swift, contrats.
3. **Prétraitement v2** — chemin décodage retenu, tests invariance SC-001.
4. **Intégration encodeur + indexeur** — uniquement espace v2 pour nouveaux encodages.
5. **Paquet texte + import** — manifeste, store, refus ancien couplage.
6. **UI réanalyse** — compteurs, Détails, pas d’auto-start.
7. **Polish** — quickstart, verification, mesures Release in-app (réserve).

## Risques

| Risque | Mitigation |
|--------|------------|
| Vignette ≠ fidélité Python | Seuils recouvrement top-10, pas égalité bitwise |
| HEIC + couleur | Même flux qu’aujourd’hui ; limites documentées M2 |
| Régression perf UI | Limiter parallélisme ; 044 pour politique globale |
| Utilisateur ne réindexe pas | Messages explicites SC-005, couverture 0% v2 |

## Références

- [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [tasks.md](tasks.md)