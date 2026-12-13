# Vérification — slice 048 (optimisation suite de tests)

**Date clôture** : 2026-12-13  
**Périmètre** : phase 1 (L1–L3) + phase 2 profils (`core` / `fast` / `integration` / `ui` / `full`).

## 1. Critères d’acceptation

| ID | Critère | Résultat |
|----|---------|----------|
| V-048-01 | `full` : **2191** passed, **81** skipped, **0** échec | **OK** (identique au AVANT du 2026-12-11 ; re-run clôture 2026-12-13) |
| V-048-02 | `full` mural ≤ 360 s (SC-048-01) | **Réserve** : médiane **~367 s** (3 passes 365–369) ; clôture **~382 s** (build froid possible) — objectif **5–6 min** atteint, seuil strict 360 dépassé de **~7 s** (médiane) |
| V-048-03 | `fast` ≤ 90 s (SC-048-02) | **OK** : **~70 s**, 1346 passed (2026-12-11) |
| V-048-07 | `core` ≤ 30 s (objectif doc) | **OK** : **~16 s**, 474 passed |
| V-048-08 | `integration` ≈ ancien fast (décompte) | **OK** : **~283 s**, **1955** passed vs **1953** ancien fast |
| V-048-04 | 3 passes `full` parallèle sans flake | **OK** |
| V-048-05 | Aucune assertion affaiblie ; mutation négatif auto-start | **OK** (voir §2) |
| V-048-06 | `swift test` = même décompte que `full` | **OK** ; mesures toujours exécutées sans variable (choix L2) |

**Gains chiffrés** (shell sans `MEDIAHUB_*`, 2026-12-11 sauf clôture) :

| Profil | Mural | passed | skipped |
|--------|------:|-------:|--------:|
| AVANT (`swift test` série) | **~548 s** (~9 min) | 2191 | 81 |
| **core** | **~16 s** | 474 | 3 |
| **fast** | **~70 s** | 1346 | 52 |
| **integration** | **~283 s** | 1955 | 56 |
| **full** | **~367 s** médiane ; **382 s** clôture 2026-12-13 | 2191 | 81 |

Journaux : `.build/test-profile-048-before-20261211-0724.log` ; `test-profile-048-full-20261211-{073830,074440,075045}.log` ; clôture `Scripts/test.sh full` 2026-12-13 (`wall_seconds=382`, `summary_cases: passed=2191 skipped=81 failed=0`).

## 2. Mutations (preuve garde auto-start)

| Mutation | Test attendu | Observé |
|----------|--------------|---------|
| Retrait `!policy.userPaused` dans `scheduleSemanticAutoStartIfNeeded` | `SemanticAutoStartTests.testNoAutoStartWhenUserPaused` | **Échec** (`waitUntil timeout`) — code restauré |

## 3. Livrables

- `AutoStartClock` : countdown UI et reprise système via `clock.sleep` (`AppModel+SemanticThroughput`, `AppModel+SemanticPause`).
- Suites sémantiques : **tearDown `async`** (suppression ~2 s fantômes / case MainActor).
- `CullingMeasureTestsGate` + `CullingScriptTestsGate` ; `--skip` selon profil ; **full** inchangé au décompte.
- `Scripts/test.sh` : `core` | `fast` | `integration` | `ui` | `full` ; nettoyage env, build unique, 3 `.xctest` parallèles en `full`.

## 4. Reportés / réserves

| Item | Statut | Raison |
|------|--------|--------|
| **L5** T051–T052 banc partagé inspecteur | **Reporté** | Fuite d’état sans reset explicite du modèle entre cas ; pilote revenu à un hôte par test ; API `attach` / `releaseWindow` retirée (non utilisée) |
| **T060** `CULLING_TEST_PARALLEL` intra-bundle | **Reporté** | Risque élevé (flakes, état partagé) ; gain limité après parallélisme inter-bundles |

## 5. Non régression

Passe `full` ×3 documentée ; re-run clôture unique vert. Pas de réécriture des specs 042–047. Essai manuel application : hors périmètre slice 048.

**Signé T072** — slice 048 clôturée avec réserves ci-dessus (2026-12-13).