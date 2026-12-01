#!/bin/bash
# Prépare un dossier de démonstration TEMPORAIRE pour essayer les collections
# intelligentes (slice 004) : 29 photos synthétiques (jamais de vraie image) avec
# des mots-clés XMP, IPTC et sidecars. L'application l'ouvre ensuite comme
# n'importe quelle bibliothèque (« Ajouter un dossier »).
#
#   Scripts/demo-library.sh                  crée /tmp/culling-demo-collections
#   Scripts/demo-library.sh /tmp/mon-essai   crée ce dossier (sous /tmp ou $TMPDIR)
#   Scripts/demo-library.sh --refresh [dossier]
#                                            applique UNE fois les modifications d'un
#                                            « autre outil » au dossier de démonstration
#                                            (pour voir une collection passer de 8 à 7)
#
# Garde-fous :
#   - le script n'écrit que dans le dossier de démonstration ;
#   - il refuse un dossier existant qui n'est pas vide (rien n'est écrasé, rien n'est
#     supprimé) et un lien symbolique ;
#   - il refuse tout dossier hors des répertoires temporaires du système : une vraie
#     bibliothèque (Photos, Lightroom, disques externes, dossier personnel) est
#     inatteignable, même par erreur de frappe ;
#   - il ne touche ni au catalogue ni au conteneur de l'application.
#
# Pour effacer la démonstration : supprimez le dossier à la main (le script ne le fait pas).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEFAULT_TARGET="/tmp/culling-demo-collections"

die() { echo "demo-library.sh : $*" >&2; exit 1; }

mode="create"
if [ "${1:-}" = "--refresh" ]; then
    mode="refresh"
    shift
fi
[ "$#" -le 1 ] || die "un seul dossier attendu."
target="${1:-$DEFAULT_TARGET}"

# Chemin absolu sans suivre de lien : on ne résout que le dossier parent, qui doit exister.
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

# Seuls les répertoires temporaires du système sont acceptés.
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
[ "$allowed" -eq 1 ] || die "refus : \"$target\" n'est pas dans un répertoire temporaire (/tmp ou \$TMPDIR). Aucune vraie bibliothèque n'est accessible à ce script."
[ ! -L "$target" ] || die "refus : \"$target\" est un lien symbolique."

if [ "$mode" = "create" ]; then
    if [ -e "$target" ]; then
        [ -d "$target" ] || die "refus : \"$target\" existe et n'est pas un dossier."
        if [ -n "$(ls -A "$target")" ]; then
            die "refus : \"$target\" existe et n'est pas vide. Choisissez un autre dossier ou supprimez celui-ci vous-même."
        fi
    fi
    cd "$ROOT"
    echo "Création de la démonstration dans $target …"
    if ! out="$(CULLING_EXPORT_FIXTURES="$target" swift test --filter "KeywordFixtureExportTests/testExportFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:|failed" >&2 || true
        die "la création a échoué."
    fi
    echo "$out" | grep -E "Fixtures écrites" || true
    [ -n "$(ls -A "$target" 2>/dev/null)" ] || die "la démonstration n'a pas été créée."
    count="$(find "$target" -type f | wc -l | tr -d ' ')"
    echo
    echo "Démonstration prête : $target ($count fichiers, 29 photos)."
    echo "Dans l'application : « Ajouter un dossier… », choisissez-le, attendez la fin de la lecture des mots-clés,"
    echo "puis Filtrer par mot-clé › Lieux › Architecture (8 photos) › Enregistrer comme collection…"
    echo "Pour voir la collection suivre les fichiers (8 → 7) : Scripts/demo-library.sh --refresh $target puis Actualiser."
else
    [ -d "$target" ] || die "refus : \"$target\" n'existe pas ; créez d'abord la démonstration."
    cd "$ROOT"
    if ! out="$(CULLING_MUTATE_FIXTURES="$target" swift test --filter "KeywordFixtureExportTests/testMutateFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:" >&2 || true
        die "refus : ce dossier n'est pas une démonstration intacte (déjà modifiée ?). Rien n'a été changé. Créez-en une nouvelle."
    fi
    echo "$out" | grep -E "Fixtures modifiées| - " || true
    echo "Modifications appliquées. Dans l'application : Actualiser (⌘R)."
fi
