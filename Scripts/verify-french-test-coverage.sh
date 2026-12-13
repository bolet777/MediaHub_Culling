#!/usr/bin/env bash
# Vérifie que les chaînes françaises produit retirées des tests CullingCore/CullingMedia
# ont une régression côté app (MediaHubCullingTests ou catalogue xcstrings).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BASE="${1:-HEAD}"
REMOVED="$(mktemp)"
trap 'rm -f "$REMOVED"' EXIT

git diff "$BASE" -- Tests/CullingCoreTests Tests/CullingMediaTests |
  rg '^-\s*XCTAssert[^"]*"([^"\\]*(?:\\.[^"\\]*)*)"' -o --no-line-number -r '$1' |
  while IFS= read -r phrase; do
    [[ "$phrase" == *'\\('* ]] && continue
    [[ "$phrase" == *'$( '* ]] && continue
    [[ "$phrase" == *'?? '* ]] && continue
    [[ "$phrase" == *'displayText'* ]] && continue
    [[ "$phrase" == *'TechnicalCopy'* ]] && continue
    [[ ${#phrase} -lt 4 ]] && continue
    echo "$phrase"
  done |
  sort -u >"$REMOVED"

missing=0
while IFS= read -r phrase; do
  [[ -z "$phrase" ]] && continue
  if rg -F --fixed-strings -q "$phrase" Tests/MediaHubCullingTests \
    || rg -F --fixed-strings -q "$phrase" Sources/MediaHubCulling/Resources/Localizable.xcstrings; then
    continue
  fi
  echo "MANQUANT (tests app ou catalogue) : $phrase"
  missing=$((missing + 1))
done <"$REMOVED"

if [[ "$missing" -gt 0 ]]; then
  echo "échec : $missing phrase(s) sans couverture"
  exit 1
fi
echo "OK : $(wc -l <"$REMOVED" | tr -d ' ') phrase(s) retirée(s) des tests bibliothèque couvertes par l'app"