# Tasks : Indexation sémantique locale persistante

**Input** : [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/)

**Statut slice** : indexation sémantique **implémentée** ; **clôture avec réserves** (pas validation produit distribuable, **pas** recherche UI, **pas** modèle embarqué). **Terminé** : fondation T001–T011, pipeline mock T013–T016, T018, invalidation cœur T020, couples T024–T026, encodeur T027–T030, effacement T031–T032, quarantaine T035, non-régression T036, mesures mock T037, doc T039, audits A1–A5, **T041** (pre-commit **2009/62/0**). **Partiel ou ouvert** : T012, T017, T019, T021–T023, T033–T034, T038, **T040**. Matrice : [verification.md](verification.md).

**Pre-commit 2026-12-09** : `.build/semantic-slice041-precommit-full-build.log` / `…-tests.log` — **2009** exécutés, **62** ignorés, **0** échec. Audit coordination : **80** tests ciblés (`.build/semantic-slice041-lifecycle-tests.log`).

**Format** : `[ID] [P?] [Story] Description — Exigences — Preuve`

## Première livraison vérifiable (incrément 1)

Fin des tâches **T001–T018** : identité catalogue + fichier sémantique vide + persistance mock + reprise + binding mismatch (US1, début US2).

**Questions bloquantes** : BQ-1 **clos** ([adaptations.md](adaptations.md)). Amendement constitution : **renforcement documentaire optionnel seulement** ([research.md](research.md) § 8).

---

## Phase 1 : Fondation (Setup)

- [x] **T001** [P] Documenter emplacement Application Support et convention nom fichier sémantique (`SemanticIndex/`) — FR-001, BQ-1 — décision consignée dans `research.md` ou `adaptations.md`
- [x] **T002** [P] Ajouter NOTICE licences Pillow + mSigLIP (texte) dans le bundle documentation app — FR-011 — fichier NOTICE référencé en review
- [x] **T003** Migration catalogue `catalog_instance_id` (UUID) dans `Sources/CullingCore/Catalog.swift` — FR-002 — test migration sur catalogue temporaire
- [x] **T004** Schéma SQLite sémantique v1 + migrations GRDB `Sources/CullingCore/SemanticIndex.swift` — FR-001, FR-003 — test ouverture `user_version`
- [x] **T005** Enregistrement `VectorSpace` v1 figé (empreintes POC) — FR-003 — test lecture métadonnées espace

---

## Phase 2 : US1 — Ouverture sûre (P1)

**Goal** : Bon index ou rien.

- [x] **T006** [US1] Création fichier sémantique avec copie `catalog_instance_id` — FR-002 — test V-09 négatif
- [x] **T007** [US1] Refus de servir si mismatch instance ou fichier legacy sans identité — FR-002 — test V-09, spec US1 scénario 3
- [x] **T008** [US1] API `openSemanticIndex(for catalog)` retourne état `bound` / `refused` / `absent` — FR-012 — test unitaire
- [x] **T009** [US1] Restauration catalogue même instance + empreintes : vecteurs servis — FR-002 — test V-10

---

## Phase 3 : US2 — Stockage et reprise (P1)

**Goal** : États, atomicité, idempotence.

- [x] **T010** [US2] Implémenter états [contracts/etats-analyse.md](contracts/etats-analyse.md) en persistence — FR-006 — test transitions
- [x] **T011** [US2] INSERT vecteur FP16 + UNIQUE `(asset_id, vector_space_id)` — FR-004 — test doublon
- [ ] **T012** [US2] Écritures transactionnelles + crash simulé — FR-007 — test V-06. **Partiel (2026-12-08)** : UNIQUE, reprise session, disque plein, **kill enfant** `SemanticIndexCrashRecoveryTests` + probe `SemanticIndexCrashProbe`. **Reste** : autres points d’écriture applicatifs / WAL hors transaction isolée du probe.
- [x] **T013** [US2] `SemanticImageEncoding` mock déterministe pour tests — FR-012 — golden blob optionnel
- [x] **T014** [US2] Deuxième passage bibliothèque inchangée : 0 appel encodeur — FR-007 — test V-02
- [x] **T015** [US2] Manque d’espace injecté → `failed`, DB lisible — FR-013 — test V-08

---

## Phase 4 : US2 — File d’indexation et concurrence (P1)

- [x] **T016** [US2] `SemanticIndexer` + protocole (miroir `KeywordIndexing`) dans `CullingMedia` — FR-008, FR-012 — test enqueue/dequeue
- [ ] **T017** [US2] Scheduler priorités [contracts/concurrence.md](contracts/concurrence.md) avec discovery/vignettes — FR-008. **Partiel (2026-12-08)** : `SemanticHeavyEncodingLimiter` + `BackgroundWorkAdmission` + `SemanticPriorityAdmissionTests` (0 encode tant que discovery/keyword signalés). **Reste** : vignettes non comptées ; pas de scheduler global unique.
- [x] **T018** [US2] Annulation coopérative + reprise file — FR-008 — test V-06 variante cancel
- [ ] **T019** [US2] Branchement `AppModel` statuts progression (sans UI recherche) — FR-012. **Partiel (2026-12-08)** : `AppModel+SemanticIndexing`, `SemanticIndexingCoordinator` (hors MainActor), `AppModelSemanticIndexingTests`. **Reste** : exposition produit / compteurs catalogue UI future.

---

## Phase 5 : US3 — Invalidation (P1)

- [x] **T020** [US3] Persistance binding + bascule `stale` + commit protégé — FR-005 — `SemanticInvalidationTests` (`testBindingDriftMarksStale`, barrier, superseded), migration `ai-v3-encoding-seq`, [invalidation-encodage.md](contracts/invalidation-encodage.md).
- [ ] **T021** [US3] Photo retirée / bibliothèque masquée → non servi — FR-014. **Partiel (2026-12-08)** : suppression / dérive chemin / bibliothèque / empreinte pendant encodage (`SemanticInvalidationTests` barrière) ; commit + `servedEmbedding`. **Reste** : bibliothèque masquée / V-04 intégration catalogue.
- [ ] **T022** [US3] Bump `VectorSpace` → stale global — FR-003. **Partiel (2026-12-08)** : `markAllStale` hors et pendant encodage (`testMarkAllStaleOnVectorSpaceChange`, `testMarkAllStaleDuringBarrierDoesNotServeStaleAsCurrent`). **Reste** : bascule automatique espace actif côté app.
- [ ] **T023** [US3] Documenter limites empreinte dans doc utilisateur développeur — FR-005 — section `verification.md`

---

## Phase 6 : US4 — Couples DNG+JPEG (P2)

- [x] **T024** [US4] Résolution unité d’analyse via `cull_capture_pair` — FR-010 — `SemanticCapturePairResolutionTests.testGroupedPairIndexesJPEGOnly`
- [x] **T025** [US4] Couple séparé : deux vecteurs possibles — FR-010 — `testSeparatedPairAllowsBothMembers`
- [x] **T026** [US4] DNG illisible / JPEG seul groupé : pas de vecteur DNG — FR-010 — `testDNGExtensionMarkedUnsupportedWhenIndexedAlone`

---

## Phase 7 : Encodeur réel et modèle (P1)

- [x] **T027** [P] [US2] Port prétraitement `pillow-bicubic-v1` — FR-003 — `MSigLIPImagePreprocessor` + opt-in `SemanticRealModelOptInTests` (cosine ≥ 0,99)
- [x] **T028** [US2] Chargement Core ML image + manifeste/hashes — FR-011 — `SemanticModelEncoderTests` + opt-in local
- [x] **T029** [US2] Retry `failed` backoff borné — FR-006 — `testRetryAfterFailureWithZeroBackoff`
- [x] **T030** [US2] Formats refusés → `unsupported` — FR-006 — `testUnsupportedFormatMarkedStable`

---

## Phase 8 : US5 — Effacement (P2)

- [x] **T031** [US5] API effacement coordonné — FR-001 — `SemanticIndexLifecycleTests` + `SemanticIndexErasure` (identité `ai_meta`, handles, sessions, `DatabasePool.close`, refus fermeture)
- [x] **T032** [US5] Rebuild complet après erase — FR-007 — `SemanticIndexingTests.testRebuildAfterEraseWithMockEncoder`

---

## Phase 9 : Sécurité et non-régression

- [ ] **T033** [P] Test V-13 : hash dossier photos avant/après run — FR-009. **Partiel (2026-12-08)** : `testCatalogDecisionsUnchangedAfterIndexEraseAndRebuild` (SHA catalogue + décisions + SHA JPEG synthétiques on-disk via `addOnDiskLibrary`).
- [ ] **T034** [P] Test V-14 : aucune connexion réseau pendant indexation — FR-009. **Partiel (2026-12-08)** : audit `Config/MediaHubCulling.entitlements` + `sandbox-exec (deny network*)` (`SemanticEntitlementTests`). **Réserve** : pas de preuve sockets pendant run Core ML ; pas de NWPath en prod.
- [x] **T035** Corruption DB sémantique tronquée → recovery — FR-007. **2026-12-08** : `testTruncatedSemanticFileRefused` ; `testCorruptIndexQuarantinedAndRecreated` (quarantaine nom unique, recréation explicite via `openOrCreate(recoverFromCorruption:)`).
- [x] **T036** Adapter / étendre suites 039 si nécessaire pour indexation couple — FR-010 — `swift test` complet vert (2026-12-08, log v2).

---

## Phase 10 : Mesures et clôture

- [x] **T037** [P] `measures.md` : 5k/20k mock (`SEMANTIC_MOCK_MEASURE`), comparer à 012 — NFR-001
- [ ] **T038** Profil RSS unload encodeur image — NFR-004. **Partiel** : opt-in réel rejoué ; pas de mesure avant/pendant/après unload processus neuf ([measures.md](measures.md)).
- [x] **T039** [P] Rédiger `verification.md` (synthétique vs réel, BQ résolues, essais manuels)
- [ ] **T040** Exécuter [quickstart.md](quickstart.md) et [checklists/indexation.md](checklists/indexation.md) — US6 — **non exécuté** (cases ouvertes ; pas de fenêtre perso / formats réels)
- [x] **T041** Passe `swift test` complète — pre-commit **2009/62/0** (`.build/semantic-slice041-precommit-full-tests.log`, 2026-12-09) ; historique v2 **1981/62/0** ; passe « finale » **1** échec layout (avant stabilisation tests UI).

---

## Audit final — correctifs (2026-12-09, sans commit)

- [x] **A1** Tentatives : préserver `attemptCount` sur `beginEncoding` (même binding) ; `revertEncodingToPending` sur annulation — `SemanticIndexAttemptsTests`, `SemanticIndexerMaxAttemptsTests`
- [x] **A2** `vectorSpaceMetadataMismatch` distinct de corruption ; pas de quarantaine sur drift — `SemanticIndexVersionRecoveryTests`
- [x] **A3** `SemanticIndexPathCoordination` admissions + mutation exclusive (scopes/jetons) — `SemanticIndexFileMutationTests` (5 cas barrière)
- [x] **A3b** Classification `databaseUnavailable` vs corruption établie — `SemanticIndexVersionRecoveryTests`
- [x] **A3c** Annulations déterministes — `SemanticIndexerCancellationAttemptsTests`
- [x] **A4** Passe `swift test` complète post-audit — journal `.build/semantic-slice041-final-full-tests.log` (**1** échec UI, réserves documentées)
- [x] **A5** Cycle de vie / clés chemin / `servedEmbeddingRecord` / revalidation `servedSemanticEmbedding` — **80** tests ciblés `EXIT:0`

---

## Dependencies (graph résumé)

```text
T001–T005 → T006–T009 (US1) → T010–T015 (storage) → T016–T019 (scheduler)
          → T020–T023 (invalidation) → T024–T026 (couples)
T027–T030 (encodeur) peut suivre T013 en parallèle partiel
T031–T032 après T010
T033–T036 après pipeline minimal (T018+)
T037–T041 clôture
```

## Mapping exigences → tâches

| Exigence | Tâches |
|---|---|
| FR-001 | T001, T004, T031 |
| FR-002 | T003, T006–T009 |
| FR-003 | T005, T022, T027–T028 |
| FR-004 | T011 |
| FR-005 | T020, T023 |
| FR-006 | T010, T029–T030 |
| FR-007 | T012, T014, T032, T035 |
| FR-008 | T016–T019 |
| FR-009 | T033–T034 |
| FR-010 | T024–T026, T036 |
| FR-011 | T002, T028 |
| FR-012 | T008, T013, T016, T019 |
| FR-013 | T015 |
| FR-014 | T021 |