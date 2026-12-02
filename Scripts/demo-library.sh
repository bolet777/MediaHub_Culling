#!/bin/bash
# Prépare un dossier de démonstration TEMPORAIRE pour essayer les collections
# intelligentes (slice 004) et manuelles (slice 005) : 29 photos synthétiques
# (jamais de vraie image) avec des mots-clés XMP, IPTC et sidecars. L'application
# l'ouvre ensuite comme n'importe quelle bibliothèque (« Ajouter un dossier »).
#
#   Scripts/demo-library.sh                  crée /tmp/culling-demo-collections
#   Scripts/demo-library.sh /tmp/mon-essai   crée ce dossier (sous /tmp ou $TMPDIR)
#   Scripts/demo-library.sh --refresh [dossier]
#                                            applique UNE fois les modifications d'un
#                                            « autre outil » au dossier de démonstration
#                                            (pour voir une collection passer de 8 à 7)
#   Scripts/demo-library.sh --vanish [dossier]
#                                            applique UNE fois, au dossier de démonstration,
#                                            trois changements d'un « autre outil » (pour voir
#                                            des photos introuvables dans une collection manuelle) :
#                                              - gothique.tiff est supprimé ;
#                                              - branche-a.jpg est renommé branche-a-renommee.jpg ;
#                                              - reunion-commune.jpg est réécrit au même chemin.
#
# `--vanish` supprime et renomme UNIQUEMENT ces trois fichiers nommés, et seulement dans un dossier
# de démonstration créé par ce script : celui-ci y pose, à la création, le marqueur
# `.culling-demo-fixtures`. Sans ce marqueur, ou avec un autre contenu, ou si le dossier ou l'un des trois
# fichiers est un lien symbolique, il refuse sans rien changer. Il ne supprime jamais un dossier et
# n'accepte aucun autre nom de fichier ; les vérifications sont faites ici, puis refaites par le code Swift
# avant la première écriture (`KeywordFixtures.vanishForMembership`).
#
# Slice 006 (personnes lues dans les métadonnées) :
#   Scripts/demo-library.sh --people [dossier]
#                                            crée /tmp/culling-demo-people (ou ce dossier) : 29 photos
#                                            synthétiques avec des noms de personnes inventés (régions MWG,
#                                            Microsoft, IPTC PersonInImage, sidecars, cas limites)
#   Scripts/demo-library.sh --people-refresh [dossier]
#                                            applique UNE fois, à ce dossier, deux changements d'un « autre
#                                            outil » : nom-complet.jpg est réécrit sans personne et
#                                            sans-metadonnees.jpg.xmp est ajouté (nom « Sophie »)
# Mêmes garde-fous que `--vanish` : dossier temporaire créé par le script (marqueur), refus d'un dossier non
# vide, d'un lien symbolique ou hors des répertoires temporaires ; deux fichiers nommés, une seule fois ; rien
# n'est supprimé. Les fixtures prouvent ce qu'elles contiennent, pas la lecture de vrais fichiers digiKam.
#
# Slice 007 (navigation par années et mois) :
#   Scripts/demo-library.sh --years [dossier]
#                                            crée /tmp/culling-demo-years (ou ce dossier) : 29 photos synthétiques
#                                            rangées en AAAA/MM (sous-dossiers, mois invalides, fichiers à la racine
#                                            d'une année, hors structure), un dossier vide et deux fichiers non pris
#                                            en charge. Dans l'application, choisissez ce dossier : c'est le dossier
#                                            PARENT, celui qui contient les années.
#   Scripts/demo-library.sh --years-refresh [dossier]
#                                            AJOUTE une seule fois quatre fichiers à ce dossier (un mois nouveau, une
#                                            année nouvelle, un fichier de plus) : ne supprime ni ne déplace rien
# Mêmes garde-fous que `--people` (marqueur, dossier temporaire, refus d'un dossier non vide ou d'un lien
# symbolique, vérifications refaites par le code Swift avant la première écriture).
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
DEFAULT_PEOPLE_TARGET="/tmp/culling-demo-people"
DEFAULT_YEARS_TARGET="/tmp/culling-demo-years"

die() { echo "demo-library.sh : $*" >&2; exit 1; }

mode="create"
if [ "${1:-}" = "--refresh" ]; then
    mode="refresh"
    shift
elif [ "${1:-}" = "--vanish" ]; then
    mode="vanish"
    shift
elif [ "${1:-}" = "--people" ]; then
    mode="people"
    shift
elif [ "${1:-}" = "--people-refresh" ]; then
    mode="people-refresh"
    shift
elif [ "${1:-}" = "--years" ]; then
    mode="years"
    shift
elif [ "${1:-}" = "--years-refresh" ]; then
    mode="years-refresh"
    shift
fi
[ "$#" -le 1 ] || die "un seul dossier attendu."
default="$DEFAULT_TARGET"
case "$mode" in
    people|people-refresh) default="$DEFAULT_PEOPLE_TARGET" ;;
    years|years-refresh) default="$DEFAULT_YEARS_TARGET" ;;
esac
target="${1:-$default}"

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

if [ "$mode" = "create" ] || [ "$mode" = "people" ] || [ "$mode" = "years" ]; then
    if [ -e "$target" ]; then
        [ -d "$target" ] || die "refus : \"$target\" existe et n'est pas un dossier."
        if [ -n "$(ls -A "$target")" ]; then
            die "refus : \"$target\" existe et n'est pas vide. Choisissez un autre dossier ou supprimez celui-ci vous-même."
        fi
    fi
    cd "$ROOT"
    echo "Création de la démonstration dans $target …"
    if [ "$mode" = "people" ]; then
        if ! out="$(CULLING_EXPORT_PEOPLE="$target" swift test --filter "PeopleFixtureExportTests/testExportPeopleFixturesWhenAskedTo" 2>&1)"; then
            echo "$out" | grep -E "error:|failed" >&2 || true
            die "la création a échoué."
        fi
    elif [ "$mode" = "years" ]; then
        if ! out="$(CULLING_EXPORT_YEARS="$target" swift test --filter "PeriodFixtureExportTests/testExportPeriodFixturesWhenAskedTo" 2>&1)"; then
            echo "$out" | grep -E "error:|failed" >&2 || true
            die "la création a échoué."
        fi
    elif ! out="$(CULLING_EXPORT_FIXTURES="$target" swift test --filter "KeywordFixtureExportTests/testExportFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:|failed" >&2 || true
        die "la création a échoué."
    fi
    echo "$out" | grep -E "Fixtures écrites" || true
    [ -n "$(ls -A "$target" 2>/dev/null)" ] || die "la démonstration n'a pas été créée."
    count="$(find "$target" -type f | wc -l | tr -d ' ')"
    echo
    echo "Démonstration prête : $target ($count fichiers, 29 photos)."
    if [ "$mode" = "years" ]; then
        echo "Dans la COPIE ISOLÉE de l'application : « Ajouter un dossier… », choisissez ce dossier (le dossier PARENT, celui qui contient"
        echo "les années, pas un dossier d'année), attendez la fin de la lecture."
        echo "L'arbre sous la bibliothèque montre : 2160 (1), 2024 (11), 2023 (11), 2022 (2), 1080 (1), Hors structure (3) ; l'en-tête dit 29."
        echo "Pour voir l'arbre suivre les fichiers : Scripts/demo-library.sh --years-refresh $target puis Actualiser (⌘R) : 33 photos."
        exit 0
    fi
    if [ "$mode" = "people" ]; then
        echo "Dans la COPIE ISOLÉE de l'application : « Ajouter un dossier… », choisissez-le, attendez la fin de la lecture."
        echo "La section PERSONNES montre Thomas 8, Camille 7, Sophie 5, Éloïse 2, Camille Durand 1."
        echo "Pour voir la lecture suivre les fichiers : Scripts/demo-library.sh --people-refresh $target puis Actualiser (⌘R)."
        exit 0
    fi
    echo "Dans l'application : « Ajouter un dossier… », choisissez-le, attendez la fin de la lecture des mots-clés,"
    echo "puis Filtrer par mot-clé › Lieux › Architecture (8 photos) › Enregistrer comme collection…"
    echo "Pour voir la collection suivre les fichiers (8 → 7) : Scripts/demo-library.sh --refresh $target puis Actualiser."
    echo "Pour les collections manuelles : rangez des photos de Lieux › Architecture dans une collection, puis"
    echo "Scripts/demo-library.sh --vanish $target et Actualiser : trois photos introuvables ou changées."
elif [ "$mode" = "vanish" ]; then
    [ -d "$target" ] || die "refus : \"$target\" n'existe pas ; créez d'abord la démonstration."
    marker="$target/.culling-demo-fixtures"
    [ ! -L "$marker" ] && [ -f "$marker" ] || die "refus : \"$target\" n'est pas un dossier de démonstration créé par ce script (marqueur absent). Rien n'a été changé."
    IFS= read -r first_line < "$marker" || true
    case "$first_line" in
        "culling-demo-fixtures v1"*) ;;
        *) die "refus : le marqueur de \"$target\" n'est pas reconnu. Rien n'a été changé." ;;
    esac
    for name in gothique.tiff branche-a.jpg reunion-commune.jpg; do
        [ ! -L "$target/$name" ] || die "refus : $name est un lien symbolique. Rien n'a été changé."
        [ -f "$target/$name" ] || die "refus : $name manque dans \"$target\" (déjà modifié ?). Rien n'a été changé."
    done
    cd "$ROOT"
    if ! out="$(CULLING_VANISH_FIXTURES="$target" swift test --filter "KeywordFixtureExportTests/testVanishFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:" >&2 || true
        die "refus : ce dossier n'est pas une démonstration intacte (déjà modifiée ?). Rien n'a été changé. Créez-en une nouvelle."
    fi
    echo "$out" | grep -E "Fixtures modifiées| - " || true
    echo "Modifications appliquées. Dans l'application : Actualiser (⌘R)."
elif [ "$mode" = "people-refresh" ]; then
    [ -d "$target" ] || die "refus : \"$target\" n'existe pas ; créez d'abord la démonstration."
    marker="$target/.culling-demo-fixtures"
    [ ! -L "$marker" ] && [ -f "$marker" ] || die "refus : \"$target\" n'est pas un dossier de démonstration créé par ce script (marqueur absent). Rien n'a été changé."
    IFS= read -r first_line < "$marker" || true
    case "$first_line" in
        "culling-demo-fixtures v1"*) ;;
        *) die "refus : le marqueur de \"$target\" n'est pas reconnu. Rien n'a été changé." ;;
    esac
    for name in nom-complet.jpg sans-metadonnees.jpg; do
        [ ! -L "$target/$name" ] || die "refus : $name est un lien symbolique. Rien n'a été changé."
        [ -f "$target/$name" ] || die "refus : $name manque dans \"$target\". Rien n'a été changé."
    done
    cd "$ROOT"
    if ! out="$(CULLING_PEOPLE_REFRESH="$target" swift test --filter "PeopleFixtureExportTests/testRefreshPeopleFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:" >&2 || true
        die "refus : ce dossier n'est pas une démonstration intacte (déjà modifiée ?). Rien n'a été changé. Créez-en une nouvelle."
    fi
    echo "$out" | grep -E "Fixtures modifiées| - " || true
    echo "Modifications appliquées. Dans l'application : Actualiser (⌘R)."
elif [ "$mode" = "years-refresh" ]; then
    [ -d "$target" ] || die "refus : \"$target\" n'existe pas ; créez d'abord la démonstration."
    marker="$target/.culling-demo-fixtures"
    [ ! -L "$marker" ] && [ -f "$marker" ] || die "refus : \"$target\" n'est pas un dossier de démonstration créé par ce script (marqueur absent). Rien n'a été changé."
    IFS= read -r first_line < "$marker" || true
    case "$first_line" in
        "culling-demo-fixtures v1"*) ;;
        *) die "refus : le marqueur de \"$target\" n'est pas reconnu. Rien n'a été changé." ;;
    esac
    for name in 2024/03/f1.jpg 2023/07/p1.jpg vrac.jpg; do
        [ ! -L "$target/$name" ] || die "refus : $name est un lien symbolique. Rien n'a été changé."
        [ -f "$target/$name" ] || die "refus : $name manque dans \"$target\". Rien n'a été changé."
    done
    cd "$ROOT"
    if ! out="$(CULLING_YEARS_REFRESH="$target" swift test --filter "PeriodFixtureExportTests/testRefreshPeriodFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:" >&2 || true
        die "refus : ce dossier n'est pas une démonstration intacte (déjà modifiée ?). Rien n'a été changé. Créez-en une nouvelle."
    fi
    echo "$out" | grep -E "Fixtures modifiées| - " || true
    echo "Modifications appliquées. Dans l'application : Actualiser (⌘R)."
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
