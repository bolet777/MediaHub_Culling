#!/usr/bin/env bash
# Slice 099 — banc de fluidité de la galerie (GalleryFluidityMeasureTests).
#
# Usage :
#   Scripts/gallery-bench.sh run      [--sizes 10000,100000] [--runs 3] [--trace on|off|both] [--endurance 10] [--label nom]
#   Scripts/gallery-bench.sh profile  --phase content-analysis [--size 100000] [--seconds 12] [--template "Time Profiler"]
#   Scripts/gallery-bench.sh report   DOSSIER...
#
# Données : uniquement des dossiers temporaires créés par le test (catalogue, cache de vignettes, originaux
# synthétiques). Aucun `sudo`, aucun vidage du cache du système : les originaux du banc sont retirés du cache par
# `msync(MS_INVALIDATE)` sur leurs propres pages. La photothèque et le cache habituels ne sont jamais touchés.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

COMMAND="${1:-}"
shift || true

SIZES="10000,100000,500000"
RUNS=3
TRACE="on"
ENDURANCE=10
LABEL=""
PHASE=""
SIZE=100000
SECONDS_TO_RECORD=12
TEMPLATE="Time Profiler"
SKIP_BUILD=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sizes) SIZES="$2"; shift 2 ;;
    --runs) RUNS="$2"; shift 2 ;;
    --trace) TRACE="$2"; shift 2 ;;
    --endurance) ENDURANCE="$2"; shift 2 ;;
    --label) LABEL="$2"; shift 2 ;;
    --phase) PHASE="$2"; shift 2 ;;
    --size) SIZE="$2"; shift 2 ;;
    --seconds) SECONDS_TO_RECORD="$2"; shift 2 ;;
    --template) TEMPLATE="$2"; shift 2 ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    *) break ;;
  esac
done

STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$ROOT/.build/gallery-bench/${STAMP}${LABEL:+-$LABEL}"

check_conditions() {
  local power display
  power=$(pmset -g batt | head -1 | sed "s/.*'\(.*\)'.*/\1/")
  display=$(pmset -g | awk '/ displaysleep /{print $2}')
  echo "alimentation : $power ; mise en veille de l'écran : ${display:-?} min (caffeinate -d la bloque)"
  if [[ "$power" != "AC Power" ]]; then
    echo "attention : sur batterie, les mesures ne sont pas comparables" >&2
  fi
}

build_release() {
  [[ $SKIP_BUILD == 1 ]] && return
  echo "== construction Release des tests =="
  swift build --build-tests -c release -Xswiftc -enable-testing 2>&1 | grep -E "error:|warning: unre|Build complete" || true
}

run_bench() {
  # $1 = trace (1/0), $2 = run id, $3 = sortie, puis variables d'environnement additionnelles
  local trace="$1" run="$2" output="$3"
  shift 3
  env CULLING_MEASURE_TESTS=1 \
      MEDIAHUB_GALLERY_TRACE="$trace" \
      MEDIAHUB_BENCH_RUN="$run" \
      MEDIAHUB_BENCH_OUTPUT="$output" \
      "$@" \
      caffeinate -d -i swift test -c release -Xswiftc -enable-testing --skip-build \
        --filter GalleryFluidityMeasureTests 2>&1 \
    | grep -E "\[099-bench\]|error|failed|passed \(" || true
}

case "$COMMAND" in
  run)
    mkdir -p "$OUT"
    check_conditions | tee "$OUT/conditions.txt"
    build_release
    traces=()
    case "$TRACE" in
      on) traces=(1) ;;
      off) traces=(0) ;;
      both) traces=(1 0) ;;
      *) echo "--trace on|off|both" >&2; exit 2 ;;
    esac
    for run in $(seq 1 "$RUNS"); do
      for trace in "${traces[@]}"; do
        echo "== passage $run/$RUNS, trace=$trace, tailles $SIZES =="
        run_bench "$trace" "r${run}-t${trace}" "$OUT/r${run}-t${trace}.jsonl" \
          MEDIAHUB_BENCH_N="$SIZES" MEDIAHUB_BENCH_ENDURANCE="$ENDURANCE" | tee -a "$OUT/console.log"
      done
    done
    python3 "$ROOT/Scripts/gallery-bench-report.py" "$OUT" | tee "$OUT/report.md"
    echo "résultats : $OUT"
    ;;
  profile)
    [[ -n "$PHASE" ]] || { echo "--phase requis (ex. content-analysis)" >&2; exit 2; }
    mkdir -p "$OUT"
    check_conditions | tee "$OUT/conditions.txt"
    build_release
    MARKER="$OUT/marker"
    # Le test écrit son pid dans le marqueur, puis attend le fichier « .go » avant la phase demandée.
    run_bench 0 "profile-$PHASE" "$OUT/profile.jsonl" \
      MEDIAHUB_BENCH_N="$SIZE" MEDIAHUB_BENCH_ONLY="$PHASE" MEDIAHUB_BENCH_ENDURANCE=0 \
      MEDIAHUB_BENCH_MARKER="$MARKER" > "$OUT/console.log" &
    BENCH=$!
    for _ in $(seq 1 1800); do [[ -s "$MARKER" ]] && break; sleep 0.2; done
    [[ -s "$MARKER" ]] || { echo "le banc n'a pas écrit son pid" >&2; wait "$BENCH"; exit 1; }
    PID=$(cat "$MARKER")
    echo "enregistrement « $TEMPLATE » du pid $PID pendant ${SECONDS_TO_RECORD} s (phase $PHASE, $SIZE entrées)"
    xcrun xctrace record --template "$TEMPLATE" --attach "$PID" --time-limit "${SECONDS_TO_RECORD}s" \
      --output "$OUT/$PHASE.trace" > "$OUT/xctrace.log" 2>&1 &
    XCTRACE=$!
    sleep 2
    touch "$MARKER.go"
    wait "$XCTRACE" || true
    wait "$BENCH" || true
    cat "$OUT/console.log"
    echo "trace : $OUT/$PHASE.trace"
    ;;
  report)
    python3 "$ROOT/Scripts/gallery-bench-report.py" "$@"
    ;;
  *)
    sed -n '2,12p' "$0"
    exit 2
    ;;
esac
