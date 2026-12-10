# Plan d’implémentation : Analyse en arrière-plan maîtrisée

**Branch** : `044-analyse-arriere-plan`  
**Spec** : [spec.md](spec.md)  
**Date** : 2026-12-10

## Résumé technique

Ajouter une **politique d’analyse** (auto-start temporisé, pause utilisateur persistée, throttle thermique/batterie) autour du pipeline existant (`SemanticIndexingCoordinator`, `SemanticIndexer+Workers`, `BackgroundWorkAdmission`). Étendre la publication d’état et **unifier** les textes Contenu. Mesurer le goulet M3→M6 **dans l’app** avant toute optimisation de sérialisation.

## Contexte technique

| Élément | Choix |
|---------|--------|
| Langage / UI | Swift, SwiftUI (Contenu, Réglages) |
| Indexation | `CullingMedia` : indexeur parallèle 043, limiteur, admission |
| État | `SemanticIndexingStatus` + nouveau mapping présentation |
| Système | `ProcessInfo.thermalState` ; IOKit power sources |
| Préférences | `UserDefaults` |
| Tests | Fakes thermique/alimentation/horloge ; opt-in mesures Release |

**Dépendances** : 041 (recovery, états), 042 (UI, analyse manuelle), 043 (v2, 4 workers), 045 (modèle prêt).

## Vérification constitution

| Principe | Conformité |
|----------|------------|
| I — Résultat visible | Analyse avance sans clic ; pause ; messages clairs |
| III — Originaux intacts | Lecture seule |
| V — Essais | Doubles ; opt-in bibliothèque test |
| VI — Accord photos réelles | Mesures opt-in TestMediaHubCulling |

Aucun amendement prévu.

## Structure des changements (implémentation future)

```
Sources/CullingMedia/
  SemanticAnalysisPolicy.swift
  SystemConditionMonitoring.swift   (thermal + power, injectable)
  SemanticWorkerCapPolicy.swift
Sources/MediaHubCulling/
  AppModel+SemanticAutoStart.swift
  AppModel+SemanticPause.swift
  ContentSearchAnalysisPresentation.swift
  ContentSearchText.swift             (bloc unique)
  Settings/…                        (réglage auto + batterie)
Tests/Support/
  SemanticAnalysisTestDoubles.swift
Tests/CullingMediaTests/
  SemanticWorkerCapPolicyTests.swift
  SemanticThroughputETATests.swift
Tests/MediaHubCullingTests/
  SemanticAutoStartTests.swift
  SemanticPauseResumeTests.swift
  ContentSearchAnalysisPresentationTests.swift
  BackgroundAnalysisMeasuresOptInTests.swift
specs/044-analyse-arriere-plan/measures.md
```

## Phases

1. **Mesures (PORTE)** — M7–M10 dans [measures.md](measures.md) ; pas d’optim perf avant remplissage.
2. **Fondation politique** — policy, worker cap, monitoring injectable.
3. **Auto-start** — timer, conditions, intégration `AppModel`.
4. **Pause / reprise** — UI + persistence + coordinateur.
5. **Présentation unifiée** — remplacer lignes redondantes Contenu.
6. **Validation** — adapter V-24 ; essais manuels checklist.

## Risques plan

- Extension `SemanticIndexingStatus` vs flags séparés : préférer **flags policy** + phase `running` pour limiter le ripple tests 041.
- Mesure UI défilement : réutiliser sonde 012 ou `GridScrollTests` sous charge indexation.