# Modèle de données — slice 044

**Scope** : préférences et état dérivé ; le schéma SQLite `ai_` reste celui de la 041.

## `SemanticAnalysisPolicy` (préférences)

| Champ | Type | Défaut | Notes |
|-------|------|--------|-------|
| `autoAnalyzeEnabled` | Bool | `true` | Réglages › Avancé |
| `skipAnalysisOnBattery` | Bool | `false` | Si true : pause auto hors secteur |
| `userPaused` | Bool | `false` | Persisté entre lancements |
| `userPausedAt` | Date? | nil | Optionnel, diagnostic |
| `lastSystemThrottleReason` | Enum? | nil | Non persisté long terme (session) |

**Stockage proposé** : `UserDefaults` clés `semantic.autoAnalyze`, `semantic.skipOnBattery`, `semantic.userPaused` — clés globales application (une bibliothèque affichée à la fois). Si besoin futur par bibliothèque : préfixer `libraryID`.

## `SystemThrottleReason`

- `thermalFair` / `thermalSerious` / `thermalCritical`
- `batteryLow` / `batteryPowerSaving` / `batteryPolicy`
- `higherPriorityWork` — découverte/mots-clés (pas pause, simple attente)

## `SemanticAnalysisPresentationState` (dérivé UI, non persisté)

```
enum SemanticAnalysisPresentationState {
  case unavailable(reason: String)     // modèle absent, hors ligne
  case notStarted(remaining: Int)
  case running(completed: Int, total: Int, eta: TimeInterval?)
  case pausedByUser(completed: Int, total: Int)
  case systemThrottled(reason: SystemThrottleReason, completed: Int, total: Int)
  case complete
}
```

**Mapping** :

- `SemanticIndexingStatus.phase` + compteurs index + `SemanticAnalysisPolicy` + observateurs système → `SemanticAnalysisPresentationState`.
- Legacy v1 : `remaining` inclut photos sans vecteur v2 servable (cohérent 043).

## `AutoStartSchedule` (runtime)

| Champ | Description |
|-------|-------------|
| `scheduledAt` | Date cible fin délai |
| `libraryID` | Bibliothèque visée |
| `cancelled` | true si conditions invalidées |

Pas de persistance : si l’app quitte pendant le délai, replanifier au prochain lancement si conditions OK.

## `ThroughputSnapshot` (runtime, ETA)

| Champ | Description |
|-------|-------------|
| `validatedTimestamps` | FIFO des dates de commit `valid` (cap 120 s) |
| `effectiveRate` | photos/s sur fenêtre 60 s |

## `WorkerCapPolicy` (injectable)

| Entrée | Sortie |
|--------|--------|
| `thermalState` | max workers 0…4 |
| `powerState` | facteur batterie |
| `baseCap` | `SemanticEncodingConcurrency.productionWorkerCount()` |

## Entités existantes (inchangées sauf usage)

- `SemanticIndexingStatus.Phase` — **étendre** en implémentation : `paused`, `throttled` **ou** garder `idle` + flags policy (décision impl. ; contrat UI utilise `SemanticAnalysisPresentationState`).
- États asset 041 : `pending`, `inProgress`, `valid`, … ([etats-analyse](../041-indexation-semantique-locale-persistante/contracts/etats-analyse.md)).

## Invariants

1. `userPaused == true` ⇒ aucun encodeur démarré (auto ou manuel) sauf override « Reprendre ».
2. `autoAnalyzeEnabled == false` ⇒ pas de `AutoStartSchedule` actif.
3. Présentation `complete` ⇒ `remaining == 0` pour espace v2 dans la vue courante.
4. Pause système ne modifie pas `userPaused`.