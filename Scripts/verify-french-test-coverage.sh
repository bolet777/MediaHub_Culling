#!/usr/bin/env bash
# Vérifie que les chaînes françaises retirées des tests produit (CullingCore, CullingMedia)
# ou de l'app (MediaHubCullingTests) existent encore dans Tests/ ou le catalogue.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ $# -lt 1 ]]; then
  echo "usage : $0 <commit-référence> (ex. b53b12a, de1afad)" >&2
  exit 2
fi
BASE="$1"

TEST_PATHS=(
  Tests/CullingCoreTests
  Tests/CullingMediaTests
  Tests/MediaHubCullingTests
)

if git diff --quiet "$BASE" -- "${TEST_PATHS[@]}"; then
  echo "échec : diff vide entre « $BASE » et l'arbre courant pour ${TEST_PATHS[*]}." >&2
  echo "Indiquez le commit de référence de la slice précédente (ex. b53b12a pour 050, de1afad pour 049)." >&2
  exit 1
fi

REMOVED="$(mktemp)"
trap 'rm -f "$REMOVED"' EXIT

filter_phrases() {
  while IFS= read -r phrase; do
    [[ "$phrase" == *'\\('* ]] && continue
    [[ "$phrase" == *'$( '* ]] && continue
    [[ "$phrase" == *'?? '* ]] && continue
    [[ "$phrase" == *'displayText'* ]] && continue
    [[ "$phrase" == *'TechnicalCopy'* ]] && continue
    [[ ${#phrase} -lt 4 ]] && continue
    # Fixtures anglaises `[TEST en] …` : ce ne sont pas des phrases françaises.
    [[ "$phrase" == '[TEST '* ]] && continue
    echo "$phrase"
  done
}

git diff "$BASE" -- "${TEST_PATHS[@]}" |
  rg '^-\s*XCTAssert[^"]*"([^"\\]*(?:\\.[^"\\]*)*)"' -o --no-line-number -r '$1' |
  filter_phrases |
  sort -u >"$REMOVED"

count="$(wc -l <"$REMOVED" | tr -d ' ')"
if [[ "$count" == "0" ]]; then
  echo "échec : aucune phrase française retirée détectée dans le diff (filtres ou périmètre incorrect ?)." >&2
  exit 1
fi

CATALOG="Sources/MediaHubCulling/Resources/Localizable.xcstrings"
set +e
missing_out="$(python3 - "$REMOVED" "$CATALOG" <<'PY'
import pathlib
import sys

removed_path, catalog_path = sys.argv[1], sys.argv[2]
phrases = [line for line in pathlib.Path(removed_path).read_text(encoding="utf-8").splitlines() if line]
catalog = pathlib.Path(catalog_path).read_text(encoding="utf-8")
haystack_parts = []
for path in pathlib.Path("Tests").rglob("*"):
    if path.suffix not in {".swift", ".md"}:
        continue
    try:
        haystack_parts.append(path.read_text(encoding="utf-8"))
    except OSError:
        pass
haystack = "\n".join(haystack_parts)

missing = [p for p in phrases if p not in catalog and p not in haystack]
for phrase in missing:
    print(phrase)
sys.exit(len(missing))
PY
)"
miss_count=$?
set -e

if [[ "$miss_count" -gt 0 ]]; then
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    echo "MANQUANT (Tests/ ou catalogue) : $line"
  done <<<"$missing_out"
  echo "échec : $miss_count phrase(s) sans couverture (référence $BASE)"
  exit 1
fi

echo "OK ($BASE) : $count phrase(s) retirée(s) des tests couvertes par Tests/ ou le catalogue"