#!/usr/bin/env bash
# Slice 048 — profils : core | fast | integration | ui | full
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

PROFILE="${1:-}"
if [[ "$PROFILE" != "core" && "$PROFILE" != "fast" && "$PROFILE" != "integration" && "$PROFILE" != "ui" && "$PROFILE" != "full" ]]; then
  echo "Usage: $0 core|fast|integration|ui|full" >&2
  exit 2
fi

CALLER_MEASURE="${CULLING_MEASURE_TESTS:-}"
CALLER_SCRIPT_BUILD="${CULLING_SCRIPT_BUILD_TESTS:-}"
CALLER_PARALLEL="${CULLING_TEST_PARALLEL:-}"
CALLER_FILTER_PANEL_SHEET="${CULLING_FILTER_PANEL_SHEET_TEST:-}"
CALLER_SHARDS="${CULLING_TEST_SHARDS:-}"

cleanup_env() {
  local name
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    unset "$name"
  done < <(env | sed -n 's/^\(MEDIAHUB_[^=]*\)=.*/\1/p')
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    unset "$name"
  done < <(env | sed -n 's/^\(CULLING_[^=]*\)=.*/\1/p')
}

cleanup_env
export CULLING_TEST_PROFILE="$PROFILE"
[[ -n "$CALLER_MEASURE" ]] && export CULLING_MEASURE_TESTS="$CALLER_MEASURE"
[[ -n "$CALLER_SCRIPT_BUILD" ]] && export CULLING_SCRIPT_BUILD_TESTS="$CALLER_SCRIPT_BUILD"
[[ -n "$CALLER_PARALLEL" ]] && export CULLING_TEST_PARALLEL="$CALLER_PARALLEL"
[[ -n "$CALLER_FILTER_PANEL_SHEET" ]] && export CULLING_FILTER_PANEL_SHEET_TEST="$CALLER_FILTER_PANEL_SHEET"
# Profil full : MediaHubCullingTests découpé en N processus xctest (classes équilibrées
# par durée, groupe série fenêtre/focus gardé dans un seul processus). 1 = un seul processus.
SHARDS="${CALLER_SHARDS:-5}"

STAMP=$(date +%Y%m%d-%H%M%S)
LOG="$ROOT/.build/test-profile-048-${PROFILE}-${STAMP}.log"
mkdir -p "$ROOT/.build"
BUNDLE_DIR="$ROOT/.build/out/Products/Debug"

# Hors fenêtre / mesures lourdes (profil integration = ancien fast).
INTEGRATION_SKIP_UI='LayoutTests|ChromeTests|InteractionTests|GridTests|SnapshotTests|HeaderSnapshotTests|CompareLayoutTests|ViewerLayoutTests'
INTEGRATION_SKIP_HEAVY='MeasureTests|TechnicalScaleProbeTests|RelocationDiscoveryTests|PerformanceMeasureTests|PerformanceCatalogMeasureTests|RelocationProposalModelTests|RelocationModelTests|testMoreThanEightHundredThumbnails'
INTEGRATION_SKIP="${INTEGRATION_SKIP_UI}|${INTEGRATION_SKIP_HEAVY}"

# Modèle + intégration app lourde (profil fast = logique / présentation pure).
FAST_SKIP_LOGIC_EXTRA='ModelTests|AppModelSemanticIndexingTests|DecisionSelectionTests|ContentSearchAnalysisTests|ContentSearchExplorationIndexingTests|ContentSearchExplorationContentionTests|ContentSearchCorpusCacheTests|ContentSearchRefreshTests|IndexingResponsivenessTests|KeywordPanelTests|KeywordFilterTests|TechnicalReadingAppTests|PreviewControllerTests|CompareControllerTests|ViewerControllerTests|ViewerModelTests|ContentSearchLegacyRecipeTests|CapturePairWriteReportTests|HEICAnalysisConversionExperimentTests|KeywordIndexingTests|KeywordRefreshTests|PeopleIndexerTests|SemanticIndexingTests|FileWriteIntegrationTests|NotesWriteActivationTests|GroupActionModelTests|GroupCollectionModelTests|PhotoDragModelTests|PhotoDragGridTests|PhotoDragSidebarTests|ManualCollectionModelTests|CollectionModelTests|PeopleModelTests|PeriodModelTests|KeywordRefreshModelTests|KeywordAssociationModelTests|RelocationProposalModelTests|RelocationLimitsModelTests|LibraryWithdrawalModelTests|FilterBarModelTests|InspectorDecisionTests|InspectorStatesTests|InspectorFooterTests|InspectorHeaderTests|InspectorFoldTests|InspectorVisibilityTests|InspectorNoWriteTests|InspectorFocusTests|InspectorSectionOrderTests|InspectorCollectionMembershipTests|InspectorHeightBudgetTests|InspectorRatingClickTests|InspectorColumnAlignmentTests|InspectorAccessibilityTests|InspectorTargetSizeTests|InspectorComparisonSnapshotTests|DecisionPresentationTests|DecisionVeilTests|DecisionMarkStyleTests|DecisionMarkGridTests|DecisionSelectionChromeTests|DecisionRejectCrossTests|DecisionCommandBronzeTests|DecisionAccessibilityTests|SidebarPresentationLayoutTests|StarLayoutTests|NoteCompactLayoutTests|ViewerDemoFixturesTests|CompatibleNoteWriteTests|ContentSearchExplorationContentionTests|CapturePairTargetTests|CapturePairLifecycleTests|CapturePairConsultationTests|CapturePairPublicationTests|CapturePairWriteReportTests|GridKeyboardTests|GridScrollTests|SelectAllTests|PhotoDragRulesTests|RereadWithoutSideEffectsTests|WritesKeepCaptureDateTests|WritesKeepGPSPositionTests|CaptureIndexingTests|LocationIndexingTests|DateFilterCharacterizationTests|NearbyFilterCharacterizationTests|LibraryToolbarCharacterizationTests|ContentQueryDateCharacterizationTests'

FAST_SKIP="${INTEGRATION_SKIP}|${FAST_SKIP_LOGIC_EXTRA}"

UI_SKIP='MeasureTests|TechnicalScaleProbeTests|PerformanceMeasureTests|PerformanceCatalogMeasureTests|testMoreThanEightHundredThumbnails'

SERIAL_UI_NOTE='FilterPanelInteractionTests|DateFilterPanelInteractionTests|ContentSearchChromeTests|HeaderSnapshotTests|ToolbarBridgingChromeTests|LibraryToolbarChromeTests'

wall_start=$(date +%s)
build_started=$(date +%s)

echo "== slice 048 profile: $PROFILE ==" | tee "$LOG"
echo "log: $LOG" | tee -a "$LOG"
echo "serial_ui: $SERIAL_UI_NOTE" | tee -a "$LOG"

swift build --build-tests 2>&1 | tee -a "$LOG"
build_secs=$(( $(date +%s) - build_started ))
echo "build_seconds=$build_secs" | tee -a "$LOG"

run_xctest_bundle() {
  local name="$1"
  local label="${2:-$1}"
  local filter="${3:-}"
  local bundle="$BUNDLE_DIR/${name}.xctest"
  if [[ ! -d "$bundle" ]]; then
    echo "missing bundle: $bundle" | tee -a "$LOG"
    return 1
  fi
  local partial="$ROOT/.build/test-profile-048-${PROFILE}-${label}-${STAMP}.partial.log"
  local args=()
  [[ -n "$filter" ]] && args=(-XCTest "$filter")
  echo "--- xctest $label ---" | tee -a "$LOG"
  set +e
  xcrun xctest ${args[@]+"${args[@]}"} "$bundle" 2>&1 | tee "$partial" | tee -a "$LOG"
  local ec=${PIPESTATUS[0]}
  set -e
  echo "bundle_exit_$label=$ec" | tee -a "$LOG"
  return "$ec"
}

run_swift_test() {
  local extra_flags=("$@")
  set +e
  swift test --skip-build "${extra_flags[@]}" 2>&1 | tee -a "$LOG"
  local ec=${PIPESTATUS[0]}
  set -e
  return "$ec"
}

aggregate_fail=0

case "$PROFILE" in
  full)
    pids=()
    if [[ "$SHARDS" -gt 1 ]]; then
      shard_index=0
      while read -r weight filter; do
        shard_index=$((shard_index + 1))
        echo "shard MediaHubCullingTests-s$shard_index: ~${weight}s" | tee -a "$LOG"
        run_xctest_bundle MediaHubCullingTests "MediaHubCullingTests-s$shard_index" "$filter" &
        pids+=($!)
      done < <(swift test list --skip-build 2>/dev/null \
        | sed -n 's|^\(MediaHubCullingTests\.[^/]*\)/.*|\1|p' | sort -u \
        | python3 "$ROOT/Scripts/test-shards.py" MediaHubCullingTests "$SHARDS" "$SERIAL_UI_NOTE" "$ROOT/.build")
      if [[ "${#pids[@]}" -eq 0 ]]; then
        echo "no shard produced for MediaHubCullingTests" | tee -a "$LOG"
        aggregate_fail=1
      fi
    else
      run_xctest_bundle MediaHubCullingTests &
      pids+=($!)
    fi
    for bundle in CullingMediaTests CullingCoreTests; do
      run_xctest_bundle "$bundle" &
      pids+=($!)
    done
    for pid in "${pids[@]}"; do
      if ! wait "$pid"; then aggregate_fail=1; fi
    done
    ;;
  core)
    if ! run_swift_test --filter CullingCoreTests; then aggregate_fail=1; fi
    ;;
  fast)
    if ! run_swift_test --skip "$FAST_SKIP"; then aggregate_fail=1; fi
    ;;
  integration)
  # Un seul processus : mêmes exclusions que l'ancien fast (série).
    if ! run_swift_test --skip "$INTEGRATION_SKIP"; then aggregate_fail=1; fi
    ;;
  ui)
    if ! run_swift_test --skip "$UI_SKIP" --filter MediaHubCullingTests --no-parallel; then aggregate_fail=1; fi
    if ! run_swift_test --skip "$UI_SKIP" --filter CullingMediaTests; then aggregate_fail=1; fi
    if ! run_swift_test --skip "$UI_SKIP" --filter CullingCoreTests; then aggregate_fail=1; fi
    ;;
esac

wall_secs=$(( $(date +%s) - wall_start ))
echo "wall_seconds=$wall_secs profile=$PROFILE" | tee -a "$LOG"

export LOG
python3 - <<'PY' | tee -a "$LOG"
import re, pathlib, os
log = pathlib.Path(os.environ["LOG"])
text = log.read_text(errors="replace")
passed = len(re.findall(r"Test Case.*passed", text))
skipped = len(re.findall(r"Test Case.*skipped", text))
failed = len(re.findall(r"Test Case.*failed", text))
print(f"summary_cases: passed={passed} skipped={skipped} failed={failed}")
for m in re.finditer(r"\t Executed (\d+) tests, with (?:(\d+) tests skipped and )?(\d+) failures", text):
    n, sk, fail = int(m.group(1)), int(m.group(2) or 0), int(m.group(3))
    if n > 50:
        print(f"summary_bundle: tests={n} skipped={sk} failures={fail}")
PY

if [[ "$aggregate_fail" -ne 0 ]]; then
  echo "PROFILE $PROFILE: FAIL" | tee -a "$LOG"
  exit 1
fi
echo "PROFILE $PROFILE: OK" | tee -a "$LOG"