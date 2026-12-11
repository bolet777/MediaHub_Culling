#!/usr/bin/env bash
# Fusionne le brouillon produit par ContentWeakMatchMeasuresOptInTests dans measures.md (première moitié).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
DRAFT="$ROOT/specs/046-rien-ne-ressort/.build-measures-draft.md"
TARGET="$ROOT/specs/046-rien-ne-ressort/measures.md"
LOG="$ROOT/.build/slice046-weak-match-measures.log"

if [[ ! -f "$DRAFT" ]]; then
  echo "Brouillon absent : lancer l’opt-in MEDIAHUB_WEAK_MATCH_MEASURES=1" >&2
  exit 1
fi

# Remplacement des sections court terme par le brouillon, en conservant M4 (PORTE).
python3 - "$ROOT" "$DRAFT" "$TARGET" <<'PY'
import pathlib, re, sys
root, draft_path, target_path = map(pathlib.Path, sys.argv[1:4])
draft = draft_path.read_text(encoding="utf-8")
target = target_path.read_text(encoding="utf-8")
start = draft.find("## Conditions (TestMediaHubCulling")
if start < 0:
    raise SystemExit("brouillon invalide")
body = draft[start:]
marker = "## M4 — Recommandation"
if marker in body:
    body = body.split(marker)[0].rstrip() + "\n\n"
# Inject before M4 in target (keep M4/M5 long terme placeholder)
out = re.sub(
    r"## Conditions \(TestMediaHubCulling[^\n]*\n.*?## M4 — Recommandation",
    body.rstrip() + "\n\n## M4 — Recommandation",
    target,
    count=1,
    flags=re.S,
)
target_path.write_text(out, encoding="utf-8")
print(f"Mis à jour : {target_path}")
PY

if [[ -f "$LOG" ]]; then
  echo "Journal : $LOG"
fi