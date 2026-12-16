# Tasks : 046 — dire quand rien ne ressort

**Input** : [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [measures.md](measures.md)

**Statut slice** : **Spécifiée (2026-12-10)** — BQ-046-1…4 **tranchées** ; **STOP implémentation** (passe speckit uniquement). PORTE : τ_abs / τ_gap + validation étiquettes toujours requises.

**Format** : `[ID] [P?] [Story] Description — Exigences — Preuve`

## PORTE — Mesures et étiquettes (obligatoire avant τ_abs / τ_gap en production)

- [x] **T000** [P] [US5] Outil planche HTML `Slice046EtiquetageTool` + `requetes-defaut.txt` + `labels-provisoires-046.json` (PROVISOIRES) — FR-009 — [outils/README.md](outils/README.md)
- [x] **T001** [P] [US5] Implémenter `ContentWeakMatchMeasuresOptInTests` + script agrégation vers [measures.md](measures.md) — US5 — journal `.build/slice046-weak-match-measures.log`
- [x] **T002** **PORTE** [US5] Exécuter opt-in sur `TestMediaHubCulling` ; remplir première moitié measures.md (courbes, candidats C-*) — SC-001 — index v2 auto sur catalogue éphémère (pas de catalogue Application Support local)
- [x] **T002b** [US5] Complément mesure **C-Z / C-S** + comparaison M3/M3b dans measures.md — contrat detection.md — sigmoïde documentée `outils/calibration-sigmoid-msiglip.md` — validé 2026-12-10 : `swift build` OK ; opt-in release ~188 s ; `measures.md` agrégé ; `swift test` voir bilan (feuille filtre opt-in ; 5 échecs liés au paquet `.vendor` présent)
- [x] **T003** **PORTE** [US5] Attendre analyse v2 **complète** `Librairie_Amateur` ; réexécuter opt-in ; compléter measures.md + recommandation règle — FR-010 — **fait le 2026-12-16 avec un outil réduit, pas l'opt-in prévu** : l'opt-in complet (`testWeakMatchMeasuresOnRealLibraryOptIn`) a été arrêté après 16 min sans résultat sur 81 102 photos ; mesure faite par un test temporaire hors dépôt (s₁, s₁₀, z₁ seulement, sans C-H1, p₁, FNR/FPR) sur `Librairie` (81 102 photos, analyse v2 complète) et `Librairie_Amateur` (12 374 photos, 9 454 analysées) ; étiquettes de Cyril sur les meilleures photos — [measures.md](measures.md) M6, M7 ; décision : option C, τ_s inchangé
- [x] **T004** **PORTE** Cyril valide étiquettes **et** taux FPR/FNR acceptables ; figer `τ_abs`, `τ_gap`, `calibrationRevision` dans contrat — BQ-046-1 — V-46-09 — **provisoire 2026-12-11** : τ_s=0,085, C-S cosinus, `calibrationRevision` `046-provisoire-2026-12-11`

---

## Phase 1 : Setup

- [x] **T005** [P] Créer `ContentWeakMatchPolicy.swift` (API pure, constantes placeholder conservatrices) — [contracts/detection.md](contracts/detection.md) — V-46-01
- [x] **T006** [P] Étendre `ContentSearchState.result` + snapshot types modèle — [data-model.md](data-model.md) — compile only
- [x] **T007** [P] Documenter commandes dans [quickstart.md](quickstart.md) §A–C — FR-009

---

## Phase 2 : US1 — Bandeau et atténuation (P1)

**Goal** : [contracts/interface.md](contracts/interface.md) §2–3

- [x] **T008** [US1] Brancher `evaluate` après `ContentRanking.rank` dans `ContentSearchController` — FR-001
- [x] **T009** [US1] Textes bandeau + « Afficher quand même » dans `ContentSearchText` — FR-006, FR-007 — V-46-03
- [x] **T010** [US1] Présentation grille atténuée + toggle `showDespiteWeakMatch` — FR-004 — V-46-04
- [x] **T011** [US1] `ContentSearchWeakMatchModelTests` + `ContentSearchWeakMatchTextTests` — US1 — V-46-02–04

---

## Phase 3 : US2 — Couverture faible (P1)

- [x] **T012** [US2] Intégrer garde E/T < 20 % dans présentation (priorité P1 research) — FR-003 — V-46-02
- [x] **T013** [US2] Tests croisés avec couverture 044 (mocks) : pas de bandeau faible sous seuil — US2

---

## Phase 4 : US3 — Afficher 200 de plus (P2)

- [x] **T014** [US3] `ContentSearchDisplayWindow` + bouton en-tête — FR-005 — V-46-05
- [x] **T015** [US3] `ContentSearchWeakMatchGridTests` (visibleCount, ordre stable) — US3

---

## Phase 5 : US4 — Requêtes courtes / edge (P2)

- [x] **T016** [US4] Documenter dans verification.md comportements vide / court / tronqué — US4
- [x] **T017** [US4] Tests policy petit k (<10) repli absolu — [contracts/detection.md](contracts/detection.md) — V-46-01

---

## Phase 6 : Finition validation

- [x] **T018** Étendre `ContentSearchNoWriteTests` si nouveaux chemins — V-46-08 (aucun nouveau chemin d’écriture)
- [ ] **T019** Campagne mutations M-46-* copie jetable — validation.md
- [ ] **T020** Remplir [checklists/essai-manuel.md](checklists/essai-manuel.md) — VoiceOver, rendu atténuation
- [x] **T021** Mettre à jour [verification.md](verification.md) (à créer à l’implémentation) + [specs/README.md](../README.md) si politique dépôt

---

## Dépendances (ordre)

```
T000 → T001 → T002 → (analyse Librairie complète) → T003 → T004
T004 débloque valeurs finales dans T005 (révision calibration)
T005–T007 parallèle après T001 (pas avant T004 pour merge prod)
T008 dépend T005 ; T009–T011 dépendent T008
T012–T013 après T009
T014–T015 après T008
```

## Parallélisation

- T000, T001, T005, T006, T007 peuvent avancer en parallèle **avant** PORTE T004.
- UI (T009–T015) peut prototyper avec seuils provisoires **non** mergés sans T004.