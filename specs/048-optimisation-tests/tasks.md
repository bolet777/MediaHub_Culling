# Tasks : 048 — optimisation suite de tests

**Input** : [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [measures.md](measures.md)

**Statut slice** : **Clôturée avec réserves (2026-12-13)** — L5 (T051–T052) et T060 reportés

**Format** : `[ID] [P?] Levier Description — Preuve`

## Phase 0 : Spec & mesure (fait)

- [x] **T000** Spec, research, measures AVANT, plan, contrats, checklist — 2026-12-11
- [x] **T001** Re-mesurer journaux 044/046 → [measures.md](measures.md)

## Phase 1 : L1 Horloge injectable (P0, ~1–1,5 min full)

- [x] **T010** [L1] Identifier points `Task.sleep` / délais réels sémantique (grep + research) — liste fichiers
- [x] **T011** [L1] Protocole `AutoStartClock` 044 réutilisé ; injection countdown + reprise système (`AppModel+SemanticThroughput`, `AppModel+SemanticPause`)
- [x] **T012** [L1] `FakeAutoStartClock` + tearDown `async` (fin du deadlock MainActor / ~2 s fantômes)
- [x] **T013** [L1] Négatifs auto-start / pause sans sleep réel
- [x] **T014** [L1] `SemanticAutoStartTests` 5 cases **0,30 s** total (était ~10 s)

## Phase 2 : L2 Opt-in mesures & scripts (P0, ~0,5–1 min full)

- [x] **T020** [L2] Mesures → `CullingMeasureTestsGate` + `--skip` profils fast/ui ; **full** inchangé (2191 passed)
- [x] **T021** [L2] Scripts exclus fast/ui sauf diff `Scripts/` (full les garde toujours)
- [x] **T022** [P] [L2] Tests/README mis à jour
- [x] **T023** [L2] `full` : **2191** passed, **81** skipped (identique au re-mesure AVANT 2026-12-11)

## Phase 3 : L4 Script profils (P0, boucle fast)

- [x] **T030** [L4] `Scripts/test.sh` (`fast` | `ui` | `full`) + nettoyage env
- [x] **T031** [L4] `--skip` regexp fast/ui (research §5 + validation)
- [x] **T032** [L4] `full` = 3 bundles équivalents `swift test`
- [x] **T033** [L4] Journaux `.build/test-profile-048-*.log`

## Phase 4 : L3 Parallèle bundles (P1, ~1,5–2 min)

- [x] **T040** [L3] Build unique + `xcrun xctest` parallèle (3 bundles)
- [x] **T041** [L3] Série UI documentée ; `ui` → `--no-parallel` sur MediaHub
- [x] **T042** [L3] 3 passes `full` vertes (367 s médiane)

## Phase 5 : L5 Hôte partagé (P1, ~1,5–3 min)

- [x] **T050** [L5] Audit fuite d’état (pilote revenu à un hôte par test ; API `attach` / `releaseWindow` retirée, code mort)
- [ ] **T051** [L5] ~~Pilote `InspectorColumnAlignmentTests` avec **reset** modèle~~ — **reporté** : fuite d’état sur banc partagé sans reset explicite du modèle entre cas ; gain limité au profil **full** ; à refaire avec reset modèle
- [ ] **T052** [L5] ~~Étendre si stable~~ — **reporté** (même raison que T051)

## Phase 2b : Profils core / fast / integration (2026-12-11)

- [x] **T080** `Scripts/test.sh` : `core` | `fast` | `integration` | `ui` | `full`
- [x] **T081** `CullingScriptTestsGate` (scripts hors core/fast/ui)
- [x] **T082** Mesures exécutées en **integration** sans `CULLING_MEASURE_TESTS`
- [x] **T083** **fast** ≤ 90 s mesuré (**70 s**, 1346 cases)

## Phase 6 : L7 parallèle intra-bundle (P2, optionnel)

- [ ] **T060** [L7] ~~Gate `CULLING_TEST_PARALLEL=1` + doc risques~~ — **reporté** : risque élevé de flakes / fuite d’état ; gain marginal une fois L3 en place ; seulement si le mur **full** redevient bloquant
- [x] **T061** [L7] Mur **full** redevenu bloquant (~403 s, 2026-12-15) : `MediaHubCullingTests` découpé par classe en 5 processus `xctest` (`Scripts/test-shards.py`, `CULLING_TEST_SHARDS`), groupe série fenêtre/focus dans un seul processus. Isolation par processus, pas `--parallel` en mémoire. Mesuré **~96 s**, 2417 / 82 inchangés, deux passes vertes

## Phase 7 : Clôture

- [x] **T070** measures.md APRÈS phase 1
- [x] **T071** Tests/README temps AVANT/APRÈS
- [x] **T072** Exécuter validation.md §1–3 ; signer [verification.md](verification.md) slice 048 — 2026-12-13

## Dépendances

```
T010–T014 (L1) ─┬─> T023
T020–T022 (L2) ─┘
T030–T033 (L4) ─> T040–T042 (L3) ─?> T050–T052 (L5)
T070 après tous leviers retenus
```

## Ordre recommandé gain/risque

1. T010–T014 + T020–T022 + T030–T033  
2. T040–T042  
3. T050–T052  
4. T060 si besoin