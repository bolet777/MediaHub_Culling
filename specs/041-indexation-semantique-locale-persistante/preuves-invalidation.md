# Preuves d’invalidation — matrice cas → tests (slice 041)

Encodeur : **simulé** (`DeterministicSemanticImageEncoder`, `BarrierSemanticImageEncoder`, `FailingSemanticImageEncoder`). Données : catalogues et index temporaires uniquement.

## Légende

- **S** = `SemanticIndexStorageTests`
- **I** = `SemanticIndexingTests`
- **V** = `SemanticInvalidationTests`

## Matrice

| Cas | Test(s) | Assertions clés |
|---|---|---|
| Dérive empreinte (hors encodage) | S `testRestoredCatalogSameInstanceDifferentFingerprintDoesNotServe` | `servedEmbedding` nil après `byteSize` changé |
| Dérive empreinte pendant encodage | V `testFingerprintChangeDuringBarrierRejectsThenReindexes` | pas de `valid` servi ; réindexation OK |
| Dérive chemin (hors encodage) | S `testServedRequiresMatchingLibraryAndRelativePath` | `servedEmbedding` nil après `UPDATE rel_path` |
| Dérive chemin pendant encodage | V `testSourceChangeDuringBarrierRejectsThenReindexes` | `encoded: 0` ; puis `servedEmbedding` non nil après 2ᵉ run |
| Même chemin via indexer | I `testPathChangeThenReindexServesVectorForNewBinding` | vecteur distinct ; `relativePath` à jour |
| Dérive bibliothèque pendant encodage | V `testLibraryChangeDuringBarrierRejectsCommit` | état ≠ `valid` ; pas servi |
| Suppression photo pendant encodage | V `testPhotoRemovedDuringBarrierRejectsCommit` | état ≠ `valid` |
| Annulation pendant encodage | V `testCancellationDuringBarrierDoesNotPublishValid` | outcome `cancelled` ; pas servi |
| Changement espace vectoriel (invalidation stock) | V `testMarkAllStaleOnVectorSpaceChange` | état `stale` ; (servi nil via `servedEmbedding`) |
| Espace vectoriel pendant encodage | V `testMarkAllStaleDuringBarrierRejectsLateCommit` | `encoded: 0` ; pas de `valid` servi (jeton `encoding_epoch`) |
| Changement d’espace + travail tardif | V `testVectorSpaceChangeLateWorkNotServedAsCurrent` | ancien espace non servi ; nouvel espace indexé |
| Photo en file derrière barrière | V `testQueuedPhotoUsesLiveCatalogBehindBarrier` | 2ᵉ photo liée au chemin muté pendant attente |
| Échec encodage + progression | I `testEncodingFailureRecordsStateAndFinalProgress` | `failed` + progression `(2,2)` |
| Échec tardif vs tentative récente | V `testLateEncodeFailureSupersededByNewerAttempt` | `.superseded` ; ligne reste `inProgress` |
| Reprise vs concurrence `inProgress` | V `testConcurrentRunDoesNotResetLiveInProgress` | pas de reprise auto ; `inProgress` du 1ᵉ run conservé |
| Session vivante / `updated_at` ancien | V `testRecoverPreservesLiveSessionDespiteOldUpdatedAt` | reprise avec session active → 0 changement |
| Reprise explicite après arrêt | S `testStuckInProgressResetsToPending` | `recoverAbandoned…([])` → `pending` |
| Photo en file (1ʳᵉ barrière seule) | V `testQueuedPhotoUsesLiveCatalogBehindBarrier` | `publish` + `FirstEncodeBarrier…` ; chemin muté servi |
| Ancien succès après succès plus récent | V `testNewerCommitWinsPreservedOverLateSuperseded` | 1er commit `.superseded` ; `servedEmbedding` = vecteur 2ᵉ |
| Séquence supersédée sans commit valide | V `testLateCommitSupersededAfterSecondBegin` | `.superseded` ; pas `valid` |
| Ancien échec après succès | V `testLateFailureDoesNotOverwriteValid` | `storeFailed` → `false` ; état reste `valid` |
| Intercalation catalogue (fenêtre encode→commit) | V `testSourceChangeDuringBarrierRejectsThenReindexes`, V `testInterleavedCatalogMutationNeverServedAsCurrent` | mutation SQL hors sérialiseur pendant barrière ; état ≠ `valid` avec binding « courant » erroné ; `servedEmbedding` nil |
| Annulation (lot rapide) | I `testCancellationReturnsCancelledOutcome` | outcome `cancelled` ; encodage partiel |
| Binding `stale` persisté | V `testBindingDriftMarksStale` | `markStaleIfBindingDrift` → état `stale` |
| Couple inchangé | I `testCapturePairRegroupDoesNotInvalidateJPEGVector` | `servedEmbedding` non nil après séparation |
| Idempotence | I `testIndexerIdempotentSecondPassSkipsEncoder` | 2ᵉ run `skipped` ; `callCount` 0 |
| Réouverture persistance | S `testCreateOpenAndReopenPersistence` | vecteur servi après `reopen()` |

## Garanties établies par les tests

1. **Lecture** : seul `servedEmbedding` avec binding complet sert un vecteur (`valid` requis).
2. **Commit** : résultat périmé ne passe pas à `valid` ; supersession par `encoding_seq` et par `encoding_epoch` (invalidation d’espace).
3. **Échec d’encodage** : `commitFailed` sur la capture ; pas de `inProgress` abandonné sans progression finale du lot.
4. **Échec tardif direct** : `storeFailed` ne remplace pas un `valid` existant.
5. **Réindexation** : après rejet, un second run encode la source actuelle (tests barrière + chemin).
6. **Préparation lot** : décisions skip / `begin` sur `catalog.photo` **courant**, pas sur un instantané du début de run.

## Références coordination

[contracts/coordination-catalogue-index.md](contracts/coordination-catalogue-index.md), [contracts/invalidation-encodage.md](contracts/invalidation-encodage.md).