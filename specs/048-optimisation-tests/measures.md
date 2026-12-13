# Mesures slice 048 — suite de tests (AVANT)

**Statut** : baseline **AVANT** implémentation, re-mesuré sur journaux du dépôt le **2026-12-11**. Section **APRÈS** à remplir au fil des leviers.

## Conditions

| Paramètre | slice044 | slice046 |
|-----------|----------|----------|
| Journal | `.build/slice044-full-swift-test.log` | `.build/slice046-full-swift-test.log` |
| Date passe | 2026-12-10 (build + tests) | 2026-12-10 16:40–16:49 |
| Commande | `swift test` (debug par défaut) | idem |
| Build debug | **14,50 s** (`Build complete!`) | **8,53 s** (incrémental) |
| Cœurs (système) | 18 | 18 |
| macOS | 26.7.3 (25G342) | idem |
| Bundles | **série** : MediaHub → Media → Core | idem |
| Tests exécutés (cases `passed`) | **2123** | **2159** |
| Tests ≥ 1 s | **129** (**317,5 s** cumulés) | **149** (**361,3 s**) |
| Tests &lt; 0,3 s | **1844** (**84,4 s**) | **1856** (**84,8 s**) |
| `Task.sleep` dans `Tests/` | **265** occurrences (rg) | idem |

### Temps mural par bundle (`All tests` → `All tests`)

| Bundle (ordre d’exécution) | slice044 | slice046 | Δ |
|-----------------------------|----------|----------|---|
| `MediaHubCullingTests` | **373,2 s** | **417,0 s** | +43,8 s (+36 cas) |
| `CullingMediaTests` | **86,3 s** | **87,9 s** | +1,6 s |
| `CullingCoreTests` | **28,1 s** | **28,8 s** | +0,7 s |
| **Somme exécution** | **487,6 s** (~8,1 min) | **533,7 s** (~8,9 min) | +46,1 s |
| **+ build (journal)** | ~502 s | ~542 s | — |

*Ne comprend pas une compilation debug « à froid » complète (~88 étapes 044), ni les relances après échec.*

## Répartition qualitative (slice046, somme des durées par case)

| Catégorie | Heuristique | Temps cumulé (approx.) | Commentaire |
|-----------|-------------|------------------------|-------------|
| Attentes ~2 s sémantique | `AppModelSemanticIndexingTests`, `SemanticAutoStartTests`, `SemanticPauseResumeTests` | **~55 s** (25 cases, plusieurs ≈ 2,1 s) | Sleep réel ou délai prod pour négatifs |
| Fenêtre / layout SwiftUI | `*LayoutTests`, `ContentSearchChromeTests`, `Inspector*`, `FilterPanel*` | **~200+ s** | Création `LibraryWindow` / hôtes par test |
| Mesures / scripts | `*MeasureTests`, `*ProbeTests`, `InstallAppScriptTests`, `RunAppScriptTests` | **~55 s** top seuls | Compilent ou I/O lourds |
| Catalogue / disque | gros `KeywordCatalogTests`, relocation discovery | majoritairement &lt; 1 s/case | quelques outliers relocation modèle |

## Top 25 classes (somme durées cases, slice046)

| Rang | Classe | Tests | Σ temps |
|------|--------|------:|--------:|
| 1 | `RelocationModelTests` | 7 | 22,8 s |
| 2 | `AppModelSemanticIndexingTests` | 10 | 21,0 s |
| 3 | `TechnicalScaleProbeTests` | 2 | 18,8 s |
| 4 | `ContentSearchChromeTests` | 3 | 16,3 s |
| 5 | `CompareModelTests` | 23 | 14,5 s |
| 6 | `InstallAppScriptTests` | 1 | 14,2 s |
| 7 | `RelocationMeasureTests` | 2 | 13,3 s |
| 8 | `InspectorColumnAlignmentTests` | 6 | 13,1 s |
| 9 | `SemanticPauseResumeTests` | 6 | 13,0 s |
| 10 | `SemanticAutoStartTests` | 5 | 11,2 s |
| 11 | `CollectionLayoutTests` | 7 | 10,9 s |
| 12 | `ContentSearchAnalysisTests` | 5 | 10,3 s |
| 13 | `FilterPanelInteractionTests` | 4 | 10,2 s |
| 14 | `ManualCollectionLayoutTests` | 7 | 10,1 s |
| 15 | `InspectorStatesTests` | 3 | 9,6 s |
| 16 | `PeopleLayoutTests` | 6 | 9,6 s |
| 17 | `InspectorLayoutTests` | 4 | 9,6 s |
| 18 | `KeywordLayoutTests` | 7 | 9,4 s |
| 19 | `ViewerModelTests` | 17 | 9,3 s |
| 20 | `InspectorHeaderTests` | 7 | 9,1 s |
| 21 | `PeriodLayoutTests` | 6 | 9,0 s |
| 22 | `ViewerDemoFixturesTests` | 6 | 8,7 s |
| 23 | `FilterBarLayoutTests` | 6 | 8,4 s |
| 24 | `InspectorDecisionTests` | 4 | 8,2 s |
| 25 | `InspectorFooterTests` | 5 | 7,5 s |

## Top 50 tests (durée case, slice046)

| s | Test |
|---:|------|
| 22,14 | `RelocationModelTests.testTheNoticesTheSidebarRowAndTheSheetKeepTheWindowMinimumSize` |
| 15,05 | `TechnicalScaleProbeTests.testReducedDecodeOfPhotographicSizesSeparatesDecodeFromCalculation` |
| 14,18 | `InstallAppScriptTests.testReleaseInstallReplacesOnlyTheBundleAndDoesNotForceStop` |
| 8,77 | `RelocationMeasureTests.testObservationOverheadAndReconciliationOfAThousandDeparturesAmongFiftyThousandPhotos` |
| 6,97 | `InspectorStatesTests.testEveryStateKeepsItsCommandsInsideTheColumnAtBothWidths` |
| 5,56 | `ContentSearchChromeTests.testClickingContentWithTheInspectorOpenKeepsTheTopVisible` |
| 5,45 | `ThumbnailLoaderTests.testMoreThanEightHundredThumbnailsStayWithinTheSharedByteBudget` |
| 5,38 | `ContentSearchChromeTests.testClickingContentKeepsTheTopOfTheWindowVisibleAtLaunchSize` |
| 5,31 | `ContentSearchChromeTests.testClickingContentKeepsTheTopOfTheWindowVisibleAtMinimumSize` |
| 5,31 | `ViewerDemoFixturesTests.testItRefusesAnyFolderThatIsNotADemoFolder` |
| 4,66 | `FilterPanelInteractionTests.testClicksOnFiltersTheVeilAndAChipReachTheirTargetWithOneClick` |
| 4,49 | `RelocationMeasureTests.testProposalCostForAThousandCopiedDeparturesAmongFiftyThousandPhotos` |
| 4,24 | `InspectorFoldTests.testChosenFoldsSurviveThreePhotoChangesAndTenTogglesWriteNothing` |
| 4,07 | `InspectorColumnAlignmentTests.testPlusGlyphsAreRenderedIdenticallyInTheSameColumn` |
| 4,01 | `InspectorNoWriteTests.testConsultingUnfoldingAndOpeningWriteNothing` |
| 3,99 | `InspectorVisibilityTests.testGridAndListUseTheFreedWidthAndResizingSettlesWithoutLosingTheSelection` |
| 3,97 | `RunAppScriptTests.testTheHabitualCommandKeepsItsBundleAndDoesNotForceStop` |
| 3,92 | `InspectorColumnAlignmentTests.testCountersFollowTheirTitleAndPlusKeepsItsColumnClosedAndOpenAtBothWidths` |
| 3,73 | `InspectorLayoutTests.testActionsDoNotToggleAndInventedAddsStayAbsent` |
| 3,70 | `TechnicalScaleProbeTests.testImageIOThumbnailDivergesFromTheAreaFormulaOnAFinePattern` |
| 3,53 | `PeopleLayoutTests.testEveryPanelStateKeepsTheLayoutForEveryFixture` |
| 3,51 | `InspectorLayoutTests.testClosedRowsDoNotClaimFalseEmptinessAndCountsStayHonest` |
| 3,50 | `PeriodIndexMeasureTests.testMeasureBuildingTheIndexAndFilteringAPeriod` |
| 3,42 | `InspectorDecisionTests.testChoicesShareOneRowAndOneGeometryInEveryState` |
| 3,32 | `InspectorVisibilityTests.testTheColumnFollowsTheRealSelectionAndKeepsItsMemory` |
| 3,17 | `FilterPanelInteractionTests.testChoosingInASectionThenApplyingWritesTheFiltersAndGivesTheKeyboardBackToTheGrid` |
| 3,09 | `ManualCollectionLayoutTests.testTheForgetAndDeletionConfirmationsAreAttachedBlockTheSortKeysAndKeepTheLayout` |
| 2,97 | `InspectorSectionOrderTests.testOpenSectionsSurviveThreePhotoChangesAndAnEmptySelection` |
| 2,80 | `FilterBarLayoutTests.testTheOpenPanelNeverMovesTheGridAndStaysInsideTheWindow` |
| 2,73 | `SidebarPresentationLayoutTests.testEmptySectionsSeparatorsMinimumWidthAndChevronTargets` |
| 2,51 | `DecisionPresentationTests.testTheMinimumWindowShowsThreeEqualChoicesAndReservesTheStars` |
| 2,48 | `SemanticPauseResumeTests.testCooperativePauseDoesNotLeaveInProgress` |
| 2,32 | `SemanticAutoStartTests.testNoAutoStartWhenSettingDisabled` |
| 2,31 | `SemanticAutoStartTests.testNoAutoStartWhileDiscoveryAdmissionActive` |
| 2,30 | `SemanticAutoStartTests.testNoAutoStartWhenUserPaused` |
| 2,24 | `InspectorFooterTests.testFooterStaysVisibleWithThreeSectionsOpenInTheMinimumWindow` |
| 2,20 | `PeriodLayoutTests.testThePeriodBarAndTheEmptyPeriodMessageKeepTheLayoutAtTheNarrowestWindow` |
| 2,19 | `HEICAnalysisConversionExperimentTests.testRepresentativeDimensionsStayInsideTheExistingProtections` |
| 2,19 | `SemanticPauseResumeTests.testNoAutoStartWhenUserPaused` |
| 2,17 | `SemanticAutoStartTests.testAutoStartFakeClockWaitsUntilAdvance` |
| 2,17 | `InspectorColumnAlignmentTests.testPillsStayLeftOfThePlusColumnAndLongKeywordsDoNotPushIt` |
| 2,16 | `SemanticBackgroundRobustnessTests.testLibraryChangeCancelsIndexingAndClearsRun` |
| 2,14 | `CompatibleNoteWriteTests.testAReadOnlyDiskImageStaysUntouched` |
| 2,12 | `AppModelSemanticIndexingTests.testStaleCallbacksIgnoredAfterLibraryChange` |
| 2,11 | `SemanticPauseResumeTests.testThrottledMessageWhileFairThermal` |
| 2,11 | `SemanticPauseResumeTests.testPauseShowsDistinctStateFromNotStarted` |
| 2,11 | `AppModelSemanticIndexingTests.testServedSemanticEmbeddingNilAfterLibraryWithdrawal` |
| 2,10 | `SemanticPauseResumeTests.testSystemPauseMessageLowBattery` |
| 2,10 | `AppModelSemanticIndexingTests.testMockServicesPublishProgressForSelectedLibrary` |

## Procédure de re-mesure (obligatoire APRÈS)

```bash
# Enregistrer journal complet
swift test 2>&1 | tee .build/test-profile-048-$(date +%Y%m%d-%H%M).log

# Profils script (après livraison)
./Scripts/test.sh fast 2>&1 | tee .build/test-profile-048-fast.log
./Scripts/test.sh ui   2>&1 | tee .build/test-profile-048-ui.log
./Scripts/test.sh full 2>&1 | tee .build/test-profile-048-full.log
```

Parser le journal comme en slice046 (durées `All tests`, top classes). Archiver les trois temps muraux + décompte.

## AVANT reconfirmé (machine locale, 2026-12-11 07:24, shell sans `MEDIAHUB_*`)

| Métrique | Valeur |
|----------|--------|
| Journal | `.build/test-profile-048-before-20261211-0724.log` |
| Build debug | **25,1 s** |
| Mural exécution (3 bundles série) | **423,4 + 87,8 + 29,1 = 540,3 s** |
| Mural `swift test` (build + tests) | **~548 s** |
| Cases `passed` | **2191** |
| Cases `skipped` | **81** |
| Échecs | **0** |

*Référence historique slice046 : **2159** passed — écart **+32** cases sur cette machine (nouveaux tests 042–047).*

## APRÈS — phase 1 (L1 horloge + L2 opt-in mesures + script profils + parallèle bundles, 2026-12-11)

| Levier | full mural (s) | fast (s) | ui (s) | Notes |
|--------|---------------:|---------:|-------:|-------|
| **L1** tearDown async + horloge UI countdown / reprise système | (inclus ci‑dessous) | — | — | `SemanticAutoStartTests` **0,30 s** / 5 cases (était ~10 s) |
| **L2** `--skip` mesures en `fast`/`ui` + garde `CullingMeasureTestsGate` | (inchangé en `full`) | **260** | **429** | `full` sans variable = **2191** passed, **81** skipped |
| **L3** build unique + 3 `.xctest` parallèles | **365–369** (3 passes) | — | — | cible SC-048-01 ≤360 : médiane **367 s** |

Journaux : `.build/test-profile-048-full-20261211-{073830,074440,075045}.log`, `…-fast-….log`, `…-ui-….log`.

| Bundle | AVANT exec (s) | APRÈS (parallèle, chemin critique) |
|--------|---------------:|-----------------------------------:|
| MediaHubCullingTests | 423,4 | ~350–360 (mur du `full`) |
| CullingMediaTests | 87,8 | chevauche Core |
| CullingCoreTests | 29,1 | chevauche Media |

**Gain `full` : ~180 s (~3,0 min)** vs `swift test` série du même jour (548 → 367 s mural).

### Contrôles mutations (négatifs auto-start)

| Mutation | Test attendu en échec | Résultat |
|----------|----------------------|----------|
| Retrait `!policy.userPaused` dans `scheduleSemanticAutoStartIfNeeded` | `SemanticAutoStartTests.testNoAutoStartWhenUserPaused` | **échec** (`waitUntil timeout`) |

## APRÈS phase 2 (profils core / fast / integration, 2026-12-11)

| Profil | Mural (s) | passed | skipped | Journal |
|--------|----------:|-------:|--------:|---------|
| **core** | **16** | 474 | 3 | `test-profile-048-core-*.log` |
| **fast** (resserré) | **70** | 1346 | 52 | `test-profile-048-fast-*.log` |
| **integration** | **283** | 1955 | 56 | `test-profile-048-integration-*.log` |

**fast** exclut en plus de integration : `*ModelTests*` lourds, inspecteur chrome, grilles clavier, etc. (regexp dans `Scripts/test.sh`).

### L5 hôte partagé

| État | Détail |
|------|--------|
| API | `InspectorTestHost.attach(bench:)` + `releaseWindow()` ajoutés |
| Pilote | `InspectorColumnAlignmentTests` — banc partagé **rejeté** (fuite d’état entre tests) ; à reprendre avec reset modèle explicite |