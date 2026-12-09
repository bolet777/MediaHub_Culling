# Vérification slice 041

**Statut** : indexation sémantique **implémentée** ; **clôture avec réserves le 2026-12-09** — pas une validation produit distribuable (modèle / licences / charge réelle / recherche UI hors périmètre). Enregistrement local en trois commits (étude, stabilisation tests UI, slice 041) ; pas de push, installation, catalogue personnel, téléchargement modèle.

**Clôture incrément initial** : 2026-12-08 (mock T001–T018).

## Périmètre

Preuves sur catalogues et bibliothèques **temporaires**. Encodeur : **JPEG/PNG** ; DNG/HEIC refusés côté image. Modèle Core ML : opt-in (`MEDIAHUB_SEMANTIC_MODEL_COMPILE`, `MEDIAHUB_SEMANTIC_CORPUS_IMAGES`).

## T041 — `swift test` complet

| Passe | Journal | Résultat |
|---|---|---|
| **Interrompue** (~15:30, >3 min) | `.build/semantic-slice041-full-tests.log` (buffer stdout) | **Non valide** : bloquée après `IndexingResponsivenessTests` ; sample `xctest` 49438 → menu SwiftUI (`PullDownMenuBridge` / `NSMenuTrackingSession`), pas IA. Processus déjà terminé à l’audit ; pas de `kill`. |
| **Réussie (2026-12-08)** | `.build/semantic-slice041-full-tests-v2.log` (`stdbuf -oL`) | **1981** exécutés, **62** ignorés, **0** échec : MediaHub **890** (+16 skip), CullingMedia **647** (+46 skip), CullingCore **444**. **Ne couvre pas** l’audit correctifs 2026-12-09. |
| **Finale (2026-12-09, avant correctif layout)** | `.build/semantic-slice041-final-full-build.log` + `.build/semantic-slice041-final-full-tests.log` | `swift build` **EXIT:0**. **2009** exécutés, **62** ignorés, **1** échec UI layout (historique). |
| **Pre-commit (2026-12-09, HEAD `328d8f7` + travail local)** | `.build/semantic-slice041-precommit-full-build.log` + `.build/semantic-slice041-precommit-full-tests.log` | `swift build` **EXIT:0** ; `swift test` **EXIT:0**. **2009** exécutés, **62** ignorés, **0** échec : MediaHub **894** (+16 skip), CullingMedia **652** (+46 skip), CullingCore **463** (+0 skip). **Référence T041 pour clôture.** |

**Layout (historique passe « finale »)** : échec **479 vs 480** observé **une fois** ; correctifs harnais `ManualCollectionLayoutTests` / `InspectorLayoutTests`. **Pre-commit** ci-dessus : suite complète **verte** après ces stabilisations (journal pre-commit).

**Tests ciblés sémantiques (après audit)** : `.build/semantic-slice041-lifecycle-tests.log` — **80** tests (filtre Semantic + AppModelSemantic), **0** échec, `EXIT:0`.

**Correctif test (hors prod)** : `InspectorLayoutTests.testActionsDoNotToggleAndInventedAddsStayAbsent` — `clickTracking` invalidait le timer avant fermeture du menu « Ajouter à une collection » ; nettoyage automatisé (sleep + `mouseUp` + `cancelTracking`), ~4 s isolé.

## Matrice T001–T041 (synthèse)

| ID | Statut | Code / preuve |
|---|:---:|---|
| T001 | fait | `adaptations.md`, `SemanticIndexPaths` |
| T002 | fait | `Resources/Pillow-LICENSE.txt`, `NOTICE-SemanticIndexing.txt` (**réserve embarquement .app** ci-dessous) |
| T003–T005 | fait | `CatalogInstanceIdentity`, `SemanticIndex`, `SemanticVectorSpace` |
| T006–T011 | fait | `SemanticIndexStorageTests`, migrations |
| T012 | partiel | `SemanticIndexCrashRecoveryTests` + probe |
| T013–T016 | fait | encodeurs mock, `SemanticIndexer` |
| T017 | partiel | `BackgroundWorkAdmission`, `SemanticPriorityAdmissionTests`, limiter 1 encode |
| T018 | fait | annulation `SemanticIndexingTests` |
| T019 | partiel | `AppModel+SemanticIndexing`, `AppModelSemanticIndexingTests` |
| T020 | fait | `SemanticInvalidationTests` |
| T021–T022 | partiel | invalidation + `servedEmbedding` ; bascule espace app limitée |
| T023 | partiel | limites empreinte : `preuves-invalidation.md` / spec |
| T024–T026 | fait | `SemanticCapturePairResolutionTests` |
| T027–T030 | fait | prétraitement, bundle, opt-in réel |
| T031–T032 | fait | `SemanticIndexLifecycleTests`, erase |
| T033–T034 | partiel | SHA synthétique ; entitlements + sandbox profile |
| T035 | fait | quarantaine + `testCorruptIndexQuarantinedAndRecreated` |
| T036 | fait | régression `swift test` v2 |
| T037 | fait | [measures.md](measures.md) + `SEMANTIC_MOCK_MEASURE` |
| T038 | partiel | pas unload processus neuf |
| T039 | fait | ce fichier |
| T040 | ouvert | [checklists/indexation.md](checklists/indexation.md) non cochée |
| T041 | fait | pre-commit **2009/62/0** (`.build/semantic-slice041-precommit-full-tests.log`) ; v2 **1981/62/0** ; passe « finale » **1** échec = historique |

## Licences / distribution

`Resources/Pillow-LICENSE.txt` et `NOTICE-SemanticIndexing.txt` sont **dans le dépôt** ; les scripts d’installation existants ne copient que l’icône — **non vérifié** qu’ils figurent dans le `.app` distribué. **Modèle Core ML non livré** dans le produit ; réserve avant release utilisateur des poids/modèle.

## Réserves explicites

- Aucune fenêtre personnelle / quickstart manuel (T040).
- Mac 8 Go, 100 k images, plafond RSS produit non prouvés.
- HEIC/DNG réels en fenêtre : hors opt-in JPEG/PNG POC.

## T012 — Interruption réelle (partiel → preuve enfant)

| Preuve | Fichier | Mécanisme |
|---|---|---|
| Rollback après SIGKILL mid-transaction | `SemanticIndexCrashRecoveryTests.testChildProcessKillMidTransactionRollsBackOpenSucceeds` | Binaire `SemanticIndexCrashProbe` : transaction ouverte, fichier sync `ready`, parent `kill(pid, SIGKILL)` ciblé, réouverture : vecteur `valid` antérieur intact |
| Reprise `inProgress` sans session | `SemanticIndexStorageTests.testStuckInProgressResetsToPending` | `recoverAbandonedInProgress` explicite |
| Disque plein simulé | `SemanticIndexingTests.testDiskFullDuringIndexingMarksFailure` | pas de `valid` partiel |

**Réserve** : le probe ne couvre pas tous les chemins d’écriture GRDB de l’app ; il prouve rollback SQLite après interruption brutale **pendant** une transaction, pas l’ensemble des scénarios V-06.

**Prérequis build** : `swift build --product SemanticIndexCrashProbe` (sinon test ignoré via `XCTSkip`).

## T031 / T032 — Effacement coordonné et intégrité fichier

| Preuve | Test |
|---|---|
| `SemanticIndex.erase` / `SemanticIndexErasure` : lien instance + `-wal`/`-shm`, orphelin conservé | `SemanticIndexLifecycleTests.testEraseRemovesOnlyLinkedSemanticFiles` |
| Identité `ai_meta` (fichier autre instance renommé) → refus, octets intacts | `testEraseRefusesRenamedForeignInstanceFile` |
| Deux handles ouverts → refus | `testEraseRefusesWhileSecondHandleOpen` |
| `shutDown` → `DatabasePool.close`, compteur handles | `testShutDownClosesDatabasePool` |
| Échec fermeture → pas de suppression | `testEraseCloseFailureLeavesFilesIntact` |
| Ancien vecteur non servi après reset | `testEraseResetDoesNotServePreviousEmbedding` |
| Handle fermé après erase | `testShutDownHandleDoesNotServeAfterErase` |
| Sessions via coordination (pas de contournement `[]`) | `testEraseRefusesWhenEncodingSessionsActive`, `SemanticIndexingTests.testEraseRefusesLiveEncodingRegistryWithoutBypass` |
| Rebuild mock post-effacement | `SemanticIndexingTests.testRebuildAfterEraseWithMockEncoder` |

## T035 — Corruption

| Preuve | Test |
|---|---|
| Fichier tronqué → refus `open` seul | `testTruncatedSemanticFileRefused` |
| Corrompu → quarantaine + recréation | `testCorruptIndexQuarantinedAndRecreated` ; `openOrCreate(recoverFromCorruption:)` |

## T033 — Catalogue et fichiers photo inchangés (V-13 partiel)

| Preuve | Test |
|---|---|
| SHA256 `catalog.sqlite` + lignes `cull_decision` + SHA256 JPEG synthétiques on-disk | `SemanticIndexingTests.testCatalogDecisionsUnchangedAfterIndexEraseAndRebuild` |

**Réserve** : pas de photothèque utilisateur réelle ; fichiers temporaires `addOnDiskLibrary` uniquement.

## Recovery — coordination sessions

| Preuve | Test |
|---|---|
| Snapshot registre + SQL sous même verrou | `SemanticInvalidationTests.testRecoverHoldsRegistryLockUntilDatabasePassCompletes` |
| Session vivante / `updated_at` ancien | `testRecoverPreservesLiveSessionDespiteOldUpdatedAt` |

## Journal tests ciblés (2026-12-08)

Filtre : `SemanticIndexStorageTests|SemanticIndexLifecycleTests|SemanticIndexCrashRecoveryTests|SemanticIndexingTests|SemanticInvalidationTests`

```bash
swift build --product SemanticIndexCrashProbe
swift test --filter 'SemanticIndexStorageTests|SemanticIndexLifecycleTests|SemanticIndexCrashRecoveryTests|SemanticIndexingTests|SemanticInvalidationTests' 2>&1 | tee .build/semantic-slice041-tests.log
```

## T027–T030 — Encodeur réel (Core ML) et politiques

| Preuve | Test / artefact |
|---|---|
| Prétraitement `pillow-bicubic-v1` | `MSigLIPImagePreprocessor`, `PillowBicubicResize` |
| Manifeste + SHA artefacts avant `MLModel` | `fixtures/msiglip-image-fp16-bundle-manifest.json`, `SemanticModelEncoderTests.testBundleManifestRejectsTamperedArtifact` |
| Refus dérive métadonnées `VectorSpace` | `testVectorSpaceRegisterRefusesMetadataDrift`, [versionnement-vector-space.md](contracts/versionnement-vector-space.md) |
| Mock ≠ espace réel | `testMockEncoderCannotIndexRealSpace` |
| Vecteurs FP16 validés (norme / fini) | `testInvalidVectorRejectedOnCommit`, `SemanticVectorFP16` |
| Formats HEIC/DNG → `unsupported` | `testUnsupportedFormatMarkedStable` |
| Retry failed (backoff/test) | `testRetryAfterFailureWithZeroBackoff` |
| Opt-in modèle local + POC 32 (cosine ≥ 0,99) | `SemanticRealModelOptInTests` — **uniquement** `MEDIAHUB_SEMANTIC_MODEL_COMPILE`, `MEDIAHUB_SEMANTIC_CORPUS_IMAGES` |
| AppModel statuts / annulation (hors MainActor lourd) | `AppModelSemanticIndexingTests` |
| Concurrence discovery / 1er encode bloqué | `SemanticCoexistenceTests` (`FirstEncodeBarrierSemanticImageEncoder`) |
| Limiter annulation 2e tâche | `SemanticHeavyEncodingLimiterTests` |
| Couples JPEG/DNG | `SemanticCapturePairResolutionTests` |
| Entitlements réseau (audit source) | `SemanticEntitlementTests` — pas de moniteur NWPath en production |
| `deinit` handle registre | `SemanticIndexLifecycleTests.testDeinitReleasesOpenHandleWithoutExplicitShutDown` |

**Opt-in local** (exemple, hors CI) :

```bash
export MEDIAHUB_SEMANTIC_MODEL_COMPILE="/…/_poc-recherche-semantique/etape-2/controle-image/compile"
export MEDIAHUB_SEMANTIC_CORPUS_IMAGES="/…/_poc-recherche-semantique/etape-1/corpus/images"
swift test --filter SemanticRealModelOptInTests
```

## T034 — Réseau (partiel)

| Preuve | Limite |
|---|---|
| `Config/MediaHubCulling.entitlements` sans `com.apple.security.network.client` | `SemanticEntitlementTests.testRepositoryEntitlementsDoNotDeclareNetworkClient` |
| Contrôle positif `sandbox-exec (deny network*)` | `testSandboxExecNetworkDenyProfileIsEnforced` (skip si `sandbox-exec` absent) |

**Réserve** : pas de preuve automatique de l’absence de sockets pendant un run Core ML réel dans le binaire test ; l’audit entitlements + le profil sandbox ne remplacent pas une instrumentation réseau processus. Aucun moniteur runtime NWPath dans l’app.

## Journal tests ciblés (incrément AppModel / concurrence)

```bash
swift build
swift test --filter 'Semantic|AppModelSemantic' 2>&1 | tee .build/semantic-slice041-increment-tests.log
```

## Mesures (T037 / T038)

Voir [measures.md](measures.md). Ne pas attribuer les RSS de `swift test` / `time -l` à l’index ou au modèle seuls.

## Non couvert (réserves)

- Branchement bundle production dans l’app (hors opt-in test).
- T038 unload explicite ; T040 formats réels checklist.

---

## Audit final — 3 points bloquants (2026-12-09)

**Contexte** : correctifs ciblés après revue ; **pas** de commit/push/install. La passe **T041 v2 (1981 / 62 skip / 0 échec, 2026-12-08)** **ne couvre pas** l’audit 2026-12-09.

> **HISTORIQUE** (audit incréments 1–2, avant passe finale du 2026-12-09) : « pas de `swift test` complet rejoué après cet audit » — **remplacé** par la passe finale documentée en table T041 (**2009 / 62 / 1**).

### Chemins de production touchés

| Sujet | Fichiers |
|---|---|
| Tentatives / annulation | `SemanticIndex.beginEncoding`, `revertEncodingToPending`, `commitFailed` ; `SemanticIndexer` (annulations) |
| Version vs corruption | `SemanticIndex.open`, `openOrCreate`, `register(vectorSpace:)` ; `SemanticIndexRefusalReason` |
| Cycle de vie par chemin | `SemanticIndexPathCoordination` ; `erase` / `quarantineCorruptSemanticFile` ; `SemanticIndexLiveCoordination` + registre session |

### Matrice cas → tests (audit)

| Cas | Test |
|---|---|
| `beginEncoding` conserve `attemptCount` (même binding) ; 3 échecs → `failed` + max ; pas d’encode ensuite | `SemanticIndexAttemptsTests.testBeginEncodingPreservesAttemptCountForSameBinding` ; `SemanticIndexerMaxAttemptsTests.testThreeFailuresReachMaxAttemptsThenNoFurtherEncode` ; `SemanticModelEncoderTests.testRetryAfterFailureWithZeroBackoff` |
| Annulation → `pending` sans incrément ; 3 annulations puis succès | `SemanticIndexAttemptsTests.testRevertEncodingToPendingDoesNotIncrementAttempts` ; `SemanticIndexerMaxAttemptsTests.testCancellationsDoNotConsumeAttemptsBeforeSuccess` |
| Échec tardif sur capture obsolète → `superseded` | `SemanticIndexAttemptsTests.testLateFailureSupersededAfterNewerEncodingAttempt` ; `SemanticInvalidationTests` (superseded existants) |
| `openOrCreate` + drift empreinte → `vectorSpaceMetadataMismatch`, **sans** quarantaine ; vecteurs intacts | `SemanticIndexVersionRecoveryTests.testOpenOrCreateRefusesMetadataDriftWithoutQuarantine` |
| DB tronquée → quarantaine + recréation | `SemanticIndexVersionRecoveryTests.testTruncatedDatabaseStillQuarantinesAndRecreates` ; `SemanticIndexLifecycleTests.testCorruptIndexQuarantinedAndRecreated` |
| `open` refusé pendant `erase` (barrière) ; session sur même path → refus erase | `SemanticIndexFileMutationTests.testOpenRefusedWhileEraseHoldsFileMutation` ; `testEraseRefusesSessionRegisteredOnSameDatabasePath` |

### Journal tests ciblés (2026-12-09)

```bash
swift build
set -o pipefail
stdbuf -oL -eL swift test --filter 'SemanticIndexAttemptsTests|SemanticIndexVersionRecoveryTests|SemanticIndexFileMutationTests|SemanticIndexerMaxAttemptsTests|SemanticIndexLifecycleTests/testCorrupt|SemanticModelEncoderTests/testRetry' \
  2>&1 | tee .build/semantic-slice041-audit-fix-tests.log
```

| Résultat | Journal |
|---|---|
| **CullingMedia** : 3 tests, 0 échec | `.build/semantic-slice041-audit-fix-tests.log` |
| **CullingCore** : 8 tests, 0 échec | idem |
| **Exit** | `0` (`pipefail` + `tee`) |

### Réserves (audit)

- Comparaison octet-à-octet du fichier SQLite après drift **non** exigée (checkpoint WAL possible) ; preuve = absence quarantaine + vecteur FP16 identique.
- Coordination chemin **in-process** seulement ([coordination-catalogue-index.md](contracts/coordination-catalogue-index.md)).
- **T041** : référence clôture = pre-commit **2009/62/0** ; passe « finale » antérieure (1 échec layout) conservée en historique.
- Slice **041 indexation sémantique** : correctifs audit couverts par **80** tests ciblés + CullingMedia/Core sémantiques dans la passe finale (**0** échec sémantique identifié). **Pas** validation produit distribuable ni recherche UI (hors périmètre).

### Audit — incrément 2 (2026-12-09)

| Cas | Tests |
|---|---|
| Mutation exclusive → `open` refusé | `SemanticIndexFileMutationTests.testOpenRefusedWhileEraseHoldsExclusiveMutation` |
| Admission ouverture → `erase` refusé | `testEraseRefusedWhileOpeningAdmissionHeld` |
| Admission session → quarantaine refusée | `testQuarantineRefusedWhileSessionAdmissionHeld` |
| Deux mutations exclusives | `testConcurrentExclusiveMutationsRefuseSecond` |
| `SQLITE_BUSY` → pas de quarantaine | `SemanticIndexVersionRecoveryTests.testOpenOrCreateDatabaseBusyPreservesFileWithoutQuarantine` |
| Annulations slot / avant encode / `CancellationError` | `SemanticIndexerCancellationAttemptsTests` (`publish` + `Task` enfant ; pas de polling `openOrCreate`) |
| Bootstrap initial concurrent (pas de troncature) | `SemanticIndexFileMutationTests.testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector` |
| Annulation post-`beginEncoding` via `cancelRunAfterCapture` | `SemanticIndexer.cancelRunAfterCapture` + test `testCancelImmediatelyAfterBeginEncodingRevertsWithoutEncode` |

**Journal** : `.build/semantic-slice041-audit-fix-v2-tests.log` — **63** tests ciblés, **0** échec, `EXIT:0` (incrément audit 2, distinct de la **passe finale** 2009/62/1).

### Cycle de vie — incrément 3 (2026-12-09)

**Journal** : `.build/semantic-slice041-lifecycle-tests.log` — **80** tests ciblés (filtre Semantic + AppModelSemantic), **0** échec, `EXIT:0` (2026-12-09, après clé chemin / `servedEmbeddingRecord` / revalidation catalogue). Test unitaire barrière busy : `.build/semantic-slice041-busy-single-test.log`, `EXIT:0`.

| Cas | Tests / code |
|---|---|
| Clé `coordinationPathKey` stable (dossiers manquants, `/var`→`/private/var`, symlink) | `SemanticIndexPathsTests` |
| `shutDown` concurrent sur même handle → un seul `didClose` | `SemanticIndexLifecycleTests.testConcurrentShutDownOnSameHandleUnregistersOnceAndSecondHandleProtectsErase` |
| Alias dossier `SemanticIndex` → même clé / compteur | `SemanticIndexFileMutationTests.testSymlinkedCatalogIndexDirectorySharesCoordinationAndOpenCount` |
| Création initiale : premier vecteur écrit sous chevauchement bootstrap | `testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector` |
| `busyMode` + AppModel hors MainActor ; `servedSemanticEmbedding` revalidé au retour (catalogue + binding) | `servedEmbeddingRecord` ; `AppModel+SemanticIndexing` ; `AppModelSemanticIndexingTests` (barrière busy) ; `testServedEmbeddingRecordVectorMatchesBindingSnapshot` |