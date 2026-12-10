# Tasks : 044 — analyse en arrière-plan maîtrisée

**Input** : [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [measures.md](measures.md)

**Statut slice** : **Spécifiée (2026-12-10)** — BQ-044-1/2/3 **tranchées** ; **STOP implémentation** (passe speckit uniquement).

**Format** : `[ID] [P?] [Story] Description — Exigences — Preuve`

## PORTE — Mesures M7–M10 (obligatoire avant optimisation perf)

- [x] **T000** [P] Implémenter `BackgroundAnalysisMeasuresOptInTests` + instrumentation phases — US6 — journal `.build/slice044-background-analysis-measures.log`
- [x] **T001** **PORTE** Exécuter opt-in Release ; remplir [measures.md](measures.md) M7–M10 — SC-001, SC-002 — validation Cyril du goulet M9

---

## Phase 1 : Setup

- [x] **T002** [P] `SemanticAnalysisPolicy` + persistence UserDefaults — [data-model.md](data-model.md) — tests lecture/écriture
- [x] **T003** [P] Protocols `ThermalStateProviding`, `PowerStateProviding`, `AutoStartClock` + fakes `Tests/Support/SemanticAnalysisTestDoubles.swift` — FR-010
- [x] **T004** [P] Documenter commandes dans [quickstart.md](quickstart.md) §B — FR-010

---

## Phase 2 : Fondation politique (bloquant)

- [x] **T005** `SemanticWorkerCapPolicy` selon [contracts/politique-thermique.md](contracts/politique-thermique.md) — FR-005 — `SemanticWorkerCapPolicyTests`
- [x] **T006** `SystemConditionMonitoring` (production + injectable) — FR-005
- [x] **T007** Brancher worker cap dans `SemanticIndexer+Workers` (cap dynamique) — FR-005 — tests parallélisme adaptés
- [x] **T008** `SemanticThroughputTracker` (ETA 60 s) — D-06 — `SemanticThroughputETATests`

---

## Phase 3 : US1 — Démarrage auto (P1)

**Goal** : [contracts/demarrage-auto.md](contracts/demarrage-auto.md)

- [x] **T009** [US1] `AppModel+SemanticAutoStart.swift` : timer, conditions, annulation — FR-002, FR-003 — V-44-01–04
- [x] **T010** [US1] Déclencher planification à l’ouverture bib / fin découverte / modèle ready — FR-002
- [x] **T011** [US1] Réglages Avancé : toggle + aide FR — FR-001
- [x] **T012** [US1] Tests `SemanticAutoStartTests` (horloge fake, admission fake) — SC-006

---

## Phase 4 : US2 — Pause / reprise (P1)

**Goal** : [contracts/pause-reprise.md](contracts/pause-reprise.md)

- [x] **T013** [US2] `AppModel+SemanticPause.swift` : pause/reprise, persistence — FR-004
- [x] **T014** [US2] Coordinateur : annulation coopérative respectant inProgress — FR-004, SC-003
- [x] **T015** [US2] UI boutons ligne d’état + Détails — FR-004
- [x] **T016** [US2] `SemanticPauseResumeTests` — V-44-05, V-44-06

---

## Phase 5 : US3 — Thermique / batterie (P1)

- [x] **T017** [US3] Réglage « Ne pas analyser sur batterie » — FR-005, BQ-044-2
- [x] **T018** [US3] Pause auto + messages + « Reprendre quand même » — FR-005 — V-44-07, V-44-08
- [x] **T019** [US3] Reprise auto anti-flap (optionnel v1 si scope réduit — documenter dans verification) — research §4

---

## Phase 6 : US4 — Présentation unique (P1)

**Goal** : [contracts/etat-analyse.md](contracts/etat-analyse.md)

- [x] **T020** [US4] `ContentSearchAnalysisPresentation` + mapping — FR-007
- [x] **T021** [US4] Refactor `FilterBar` / panneaux : retirer redondances (`contentSearchLowShareNotice`, etc.) — FR-007
- [x] **T022** [US4] Textes `ContentSearchText` + accessibilité — SC-005 — `ContentSearchAnalysisPresentationTests`
- [x] **T023** [US4] ETA dans libellé S3 — D-06 / BQ-044-3

---

## Phase 7 : US5 — Reprise robuste (P1)

- [x] **T024** [US5] Changement bibliothèque : cancel + état présentation — FR-008 — V-44-11
- [x] **T025** [US5] Hors ligne / retour online : replanifier auto-start — FR-008
- [x] **T026** [US5] Étendre tests recovery si gap — SC-004 — V-44-10

---

## Phase 8 : US6 + validation 042 (P2)

- [x] **T027** [US6] Extension `IndexingResponsivenessTests` ou opt-in scroll sous indexation — SC-002 — V-44-15
- [x] **T028** Adapter `ContentSearchAnalysisTests` pour V-44-13 (auto conditionnel + scénario sans auto) — FR-013
- [x] **T029** [P] `verification.md` + matrice [contracts/validation.md](contracts/validation.md)
- [x] **T030** [P] Mettre à jour `tests/README.md` — suites 044

---

## Phase 9 : Polish

- [x] **T031** [P] NOTICE / aide utilisateur si libellés visibles hors Contenu — FR-001 (réglages + indicateur global)
- [ ] **T032** Essai manuel [checklists/essai-manuel.md](checklists/essai-manuel.md) — utilisateur
- [x] **T033** [P] Mettre à jour [07-slices-possibles.md](../../docs/05-recherche-semantique/07-slices-possibles.md) statut **implémentée** à la clôture (sauf T032)

---

## Dépendances

```text
T000 → T001 (PORTE perf) avant toute optim hors T007 cap
T002–T008 → T009–T019 (policy avant auto/pause/thermique)
T020–T023 peut suivre T013 en parallèle partiel
T024–T026 après T013–T014
T028 après T009
```

## Ordre d’exécution recommandé

1. T002–T008 (fondation + PORTE mesures en parallèle si Cyril valide opt-in)
2. T009–T012 (auto-start)
3. T013–T016 (pause)
4. T017–T019 (thermique/batterie)
5. T020–T023 (UI unique)
6. T024–T026 (robustesse)
7. T027–T033 (validation / clôture)