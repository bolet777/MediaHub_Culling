#!/bin/bash
# Dossier temporaire de la slice 014 : un HEIC synthétique, un JPEG, et soit une
# limite de profondeur ou de carte de gain, soit un HEIC tronqué. Aucune photo
# personnelle, aucun fichier d'iPhone, aucun téléchargement.
#
#   Scripts/demo-heic-indicators.sh
#   Scripts/demo-heic-indicators.sh /tmp/culling-014-demo
#
# Le script refuse un dossier hors /tmp ou $TMPDIR, un lien symbolique et un
# dossier qui n'est pas vide. Il ne supprime rien. Il n'installe rien.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEFAULT_TARGET="/tmp/culling-014-demo"

die() { echo "demo-heic-indicators.sh : $*" >&2; exit 1; }

[ "$#" -le 1 ] || die "un seul dossier attendu."
target="${1:-$DEFAULT_TARGET}"
case "$target" in
    /*) ;;
    *) target="$PWD/$target" ;;
esac
parent="$(dirname "$target")"
[ -d "$parent" ] || die "le dossier parent n'existe pas : $parent"
parent="$(cd "$parent" && pwd -P)"
target="$parent/$(basename "$target")"
case "$(basename "$target")" in
    ""|"."|"..") die "nom de dossier invalide." ;;
esac

allowed=0
tmp_real="$(cd "${TMPDIR:-/tmp}" 2>/dev/null && pwd -P || true)"
for base in /tmp /private/tmp /var/folders /private/var/folders "$tmp_real"; do
    [ -n "$base" ] || continue
    base="$(cd "$base" 2>/dev/null && pwd -P || true)"
    [ -n "$base" ] || continue
    case "$target" in
        "$base"/*) allowed=1 ;;
    esac
done
[ "$allowed" -eq 1 ] || die "refus : \"$target\" n'est pas dans un répertoire temporaire (/tmp ou \$TMPDIR). Aucune vraie bibliothèque n'est accessible."
[ ! -L "$target" ] || die "refus : \"$target\" est un lien symbolique."
if [ -e "$target" ]; then
    [ -d "$target" ] || die "refus : \"$target\" existe et n'est pas un dossier."
    if [ -n "$(ls -A "$target")" ]; then
        die "refus : \"$target\" existe et n'est pas vide. Choisissez un autre dossier ou supprimez celui-ci vous-même."
    fi
fi

cd "$ROOT"
echo "Création de la démonstration dans $target …"
if ! out="$(CULLING_EXPORT_HEIC="$target" swift test --filter HEICIndicatorExportTests/testExportHEICDemoWhenAskedTo 2>&1)"; then
    echo "$out" | grep -E "error:|failed|Encodeur HEIC" >&2 || true
    die "la création a échoué."
fi
echo "$out" | grep -E "Fixtures écrites|Compte rendu|Encodeur HEIC" || true
if echo "$out" | grep -q "Encodeur HEIC absent"; then
    die "encodeur HEIC absent. La démonstration ne se fait pas. Rien n'a été téléchargé."
fi
[ -n "$(ls -A "$target" 2>/dev/null)" ] || die "la démonstration n'a pas été créée."
echo
echo "Démonstration prête : $target"
echo "Application : ./Scripts/run-app.sh"
echo "Ouvrez ce dossier par le panneau de l'application de développement. Les trois contrôles sont dans specs/014-heic-indicators/quickstart.md."
echo "Aucun de ces fichiers n'est une photo d'iPhone ou d'appareil."
