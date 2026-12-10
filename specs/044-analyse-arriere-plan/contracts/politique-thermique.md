# Contrat : Politique thermique et batterie

## Observateurs

- **Thermique** : `ProcessInfo.processInfo.thermalState` (`.nominal`, `.fair`, `.serious`, `.critical`).
- **Alimentation** : sur secteur vs batterie ; niveau approximatif % ; **Low Power Mode** (`ProcessInfo.isLowPowerModeEnabled`).

Les deux sont **injectables** en tests.

## Plafond workers (secteur, thermique seule)

| État | Workers max |
|------|-------------|
| `nominal` | `min(4, productionWorkerCount())` |
| `fair` | `2` |
| `serious` | `1` |
| `critical` | `0` → **pause auto** après image courante |

## Batterie (hors secteur)

| Condition | Comportement |
|-----------|--------------|
| Réglage « Ne pas analyser sur batterie » **ON** | Pause auto (comme `critical`) |
| Low Power Mode | Pause auto |
| Niveau ≤ **20 %** (seuil testable) | Pause auto |
| Sinon | Workers = `min(1, cap thermique)` |

Sur secteur : ignorer les lignes batterie sauf Low Power Mode sur portable branché (rare) → traiter comme `fair`.

## Pause automatique vs ralentissement

- **Ralentissement** : workers réduits, run continue → UI `systemThrottled` raison `thermalFair` etc.
- **Pause auto** : workers 0, coordinateur arrêté proprement → UI « En pause (chaleur) » / « En pause (batterie faible) ».

## Reprise automatique (sans geste)

- Après pause auto **uniquement** : quand thermique redevient `nominal` ou `fair` **et** batterie OK **et** pas `userPaused`, relancer run avec délai **30 s** (anti-flap) — **à implémenter** ; sinon reprise manuelle seule en v1 minimale (**recommandation** : reprise auto + bouton force).

## Messages utilisateur (français)

| Situation | Texte court |
|-----------|-------------|
| Ralenti chaleur | « Analyse ralentie : le Mac est chaud. » |
| Pause chaleur | « Analyse en pause : le Mac est très chaud. » |
| Batterie | « Analyse en pause : batterie faible. » |
| Réglage batterie | « Analyse en pause : sur batterie (réglage). » |

Bouton : **« Reprendre quand même »** — affiche alerte si `critical` ou batterie faible : « L’analyse peut réchauffer l’appareil ou vider la batterie plus vite. »

## Tests

- Fake thermal : `fair` → assert 2 workers actifs max.
- Fake `critical` → assert pause après 1 photo simulée.
- Fake battery 15 % → pause.
- `skipAnalysisOnBattery` true + sur batterie → pause immédiate après image courante.