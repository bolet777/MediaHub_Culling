# Plan d'implémentation : Modèle embarqué

**Branch** : `045-modele-embarque`  
**Spec** : [spec.md](spec.md)  
**Date** : 2026-12-10

## Résumé technique

Copier le paquet sémantique v2 (manifestes 042 + texte 043) dans `Contents/Resources/SemanticModelBundle/` pendant `run-app.sh` / `install-app.sh`, avec vérification SHA avant signature. À l'exécution, résoudre la racine du paquet : override dev → import remplacement → embarqué. Introduire garde d'intégrité avec marqueur build + cache versionné. Adapter UI Contenu (plus d'import principal) et Réglages avancés (remplacer / rétablir). Mettre à jour NOTICE et `.gitignore`. Mesures Release dans [measures.md](measures.md).

## Contexte technique

| Élément | Choix |
|---|---|
| Paquet | Même contrat [042 modele-texte](../042-recherche-par-contenu/contracts/modele-texte.md) + espace v2 [043](../043-recette-image-v2/contracts/espace-vectoriel-v2.md) |
| Encodage | `SemanticModelBundle.loadProductionImageWeights`, `SemanticTextBundle`, tokenizer depuis paquet actif |
| Store | `SemanticModelStore` conservé pour **remplacement** uniquement |
| Lancement | Évolution `SemanticModelLaunch`, `AppModel+ContentSearchModel`, `SemanticIndexingServices.configured` |
| Build | `Scripts/embed-semantic-model.sh` (nouveau, appelé par run-app + install-app) |
| Tests | Fixtures légères ; pas de poids dans Git |

**Dépendances** : 041, 042, 043 implémentées.

## Vérification constitution

| Principe | Conformité |
|---|---|
| I — Résultat visible | Recherche par contenu sans friction modèle |
| III — Originaux intacts | Lecture seule photos ; pas d'écriture index pour embed |
| IV — Données non confondues | Un seul paquet actif ; espace v2 |
| V — Essais | Mock par défaut ; opt-in paquet réel |
| VI — Accord photos | Mesures sur copies / TestMediaHubCulling inchangées |
| Sandbox / pas de réseau | Inchangé |

**Amendement constitutionnel** : non proposé (embarquage = mode de livraison du même modèle local).

**BLOQUANT-L1** : hors constitution — gouvernance release.

## Structure des changements (implémentation future)

```
Scripts/
  embed-semantic-model.sh          # copie + verify + integrity.json
  run-app.sh                       # appel embed avant codesign
  install-app.sh                   # idem
Sources/CullingMedia/
  SemanticModelBundleLocator.swift # + embarqué Bundle.main
  EmbeddedSemanticPackageGuard.swift
  SemanticModelLaunch.swift        # ordre résolution
Sources/MediaHubCulling/
  AppModel+ContentSearchModel.swift  # UI états, rétablir embarqué
Resources/
  NOTICE-SemanticIndexing.txt
  (évent.) Apache-2.0.txt            # si BLOQUANT-L2 clos
Tests/
  EmbedSemanticModelScriptTests.swift
  EmbeddedSemanticPackageGuardTests.swift
  MediaHubCullingTests/ContentSearchModelAvailabilityTests.swift (étendre)
.gitignore                         # .vendor/
```

## Phases

1. **Build** — script embed, tests script, quickstart préparation paquet.
2. **Runtime résolution + intégrité** — locator, guard, launch, indexing services.
3. **UI** — retirer import du chemin nominal ; réglages avancés.
4. **Migration** — cache optional cleanup import redondant ; tests migration.
5. **Licence NOTICE** — texte selon L2 (peut être blocage release).
6. **Mesures** — M1–M4 Release → measures.md.

## Risques

| Risque | Mitigation |
|---|---|
| `.app` > 1 Go | Documenter ; install-app destination disk |
| CI sans vendor | Message build ; pas de faux vert |
| Licence | Réserve verification.md |
| Régression 042 tests | Locator injectable ; ordre dev override |

## Références

- [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [tasks.md](tasks.md)