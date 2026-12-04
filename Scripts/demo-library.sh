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
# Slice 008 (retrouver une photo renommée ou déplacée, livraison 1) :
#   Scripts/demo-library.sh --relocation [dossier]
#                                            crée /tmp/culling-demo-relocation (ou ce dossier) : 20 photos synthétiques
#                                            (2024/03 et 2024/04). Dans l'application : ajoutez le dossier, posez des
#                                            décisions (P, X) et rangez-en deux dans une collection, puis ACTUALISEZ UNE
#                                            FOIS (⌘R) pour prendre la référence des fichiers.
#   Scripts/demo-library.sh --relocation-move [dossier] rangement
#                                            renomme un fichier, en déplace un dans un nouveau sous-dossier et échange
#                                            les noms de deux autres (une seule fois). Actualisez (⌘R).
#   Scripts/demo-library.sh --relocation-move [dossier] remplacement
#                                            remplace une photo par une AUTRE image au même chemin (une seule fois) :
#                                            ses décisions sont mises à part, jamais données à l'autre image.
# Slice 008, livraison 2 (propositions à confirmer) :
#   Scripts/demo-library.sh --relocation-move [dossier] copie
#                                            copie IMG_1015 vers 2024/06/Sauvegarde/ en gardant sa date, puis supprime
#                                            l'original (une seule fois) : AUTRE fichier, donc une proposition à confirmer.
#   Scripts/demo-library.sh --relocation-move [dossier] retouche
#                                            supprime IMG_1018 et ajoute une AUTRE image sans rapport (une seule fois) :
#                                            aucune proposition, rattachement à la main.
# Mêmes garde-fous que `--years` ; rien n'est supprimé, hormis le seul fichier nommé remplacé à l'étape « remplacement »,
# l'original copié à l'étape « copie » et le fichier nommé à l'étape « retouche ».
#
# Slice 009 (vue agrandie et zoom à 100 %) :
#   Scripts/demo-library.sh --viewer [dossier]
#                                            crée /tmp/culling-demo-viewer (ou ce dossier) : une mire (3000 x 2000, carré
#                                            de 200 x 200 px), deux scènes à texture fine (4000 x 3000), huit orientations
#                                            EXIF, des images extrêmes (minuscule, panorama, portrait, 48 Mpx), des
#                                            formats (TIFF, GIF animé, HEIC si l'encodeur existe, WebP) et des fichiers qui
#                                            échouent (0 octet, texte déguisé, tronqué, un fichier à supprimer)
#   Scripts/demo-library.sh --viewer-move [dossier] disparition|grande
#                                            disparition : supprime UNE fois a-supprimer.jpg
#                                            grande      : ajoute UNE fois trop-grande-12000x9000.png (108 millions de
#                                                          pixels, au-delà du plafond du 100 %)
# Mêmes garde-fous que `--years` (marqueur, dossier temporaire, refus d'un dossier non vide ou d'un lien symbolique,
# vérifications refaites par le code Swift avant la première écriture). Rien d'autre n'est supprimé.
#
# Slice 010 (comparer deux photos) :
#   Scripts/demo-library.sh --selection [dossier]
#                                            crée /tmp/culling-demo-selection (ou ce dossier) : vue-01.jpg … vue-36.jpg
#                                            (numéro et couleur dessinés) et vue-37-a-supprimer.jpg
#   Scripts/demo-library.sh --selection-move [dossier] disparition
#                                            supprime vue-37-a-supprimer.jpg, une seule fois
#   Scripts/demo-library.sh --compare [dossier]
#                                            crée /tmp/culling-demo-compare (ou ce dossier) : des prises proches (nette et
#                                            légèrement adoucie), deux tailles, un paysage et un portrait EXIF 6, cinq
#                                            voisines distinguables par leur nombre de barres, et des fichiers qui échouent
#                                            (0 octet, un bon, un à supprimer). Aucune grande image : elles viennent de `grandes`.
#   Scripts/demo-library.sh --compare-move [dossier] disparition|grandes
#                                            disparition : supprime UNE fois prise-5-a-supprimer.jpg
#                                            grandes     : ajoute UNE fois grande-6a.png (48 Mpx) et grande-6b.png (56 Mpx),
#                                                          dont la somme dépasse le budget partagé de 100 millions
# Mêmes garde-fous que `--viewer` (marqueur, dossier temporaire, refus d'un dossier non vide ou d'un lien symbolique,
# vérifications refaites par le code Swift avant la première écriture). Rien d'autre n'est supprimé.
#
# Slice 012 (grandes bibliothèques) :
#   Scripts/demo-library.sh --performance [dossier] [nombre]
#                                            crée /tmp/culling-demo-performance (ou ce dossier) : `nombre` très petites
#                                            images synthétiques (5 000 par défaut, 50 000 au plus) rangées en AAAA/MM,
#                                            et un sidecar XMP avec un mot-clé toutes les 100 photos. Dans l'application :
#                                            « Ajouter un dossier… », puis changez de vue, ouvrez une collection, actualisez.
# Mêmes garde-fous que `--years` (marqueur, dossier temporaire, refus d'un dossier non vide ou d'un lien symbolique).
# Le script ne supprime rien ; il ne fait que créer.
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
DEFAULT_RELOCATION_TARGET="/tmp/culling-demo-relocation"
DEFAULT_VIEWER_TARGET="/tmp/culling-demo-viewer"
DEFAULT_COMPARE_TARGET="/tmp/culling-demo-compare"
DEFAULT_SELECTION_TARGET="/tmp/culling-demo-selection"
DEFAULT_STARS_TARGET="/tmp/culling-demo-stars"
DEFAULT_FILE_WRITE_TARGET="/tmp/culling-demo-file-write"
DEFAULT_PERFORMANCE_TARGET="/tmp/culling-demo-performance"
DEFAULT_PERFORMANCE_COUNT=5000
MAXIMUM_PERFORMANCE_COUNT=50000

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
elif [ "${1:-}" = "--relocation" ]; then
    mode="relocation"
    shift
elif [ "${1:-}" = "--relocation-move" ]; then
    mode="relocation-move"
    shift
elif [ "${1:-}" = "--viewer" ]; then
    mode="viewer"
    shift
elif [ "${1:-}" = "--viewer-move" ]; then
    mode="viewer-move"
    shift
elif [ "${1:-}" = "--compare" ]; then
    mode="compare"
    shift
elif [ "${1:-}" = "--compare-move" ]; then
    mode="compare-move"
    shift
elif [ "${1:-}" = "--selection" ]; then
    mode="selection"
    shift
elif [ "${1:-}" = "--stars" ]; then
    mode="stars"
    shift
elif [ "${1:-}" = "--file-write" ]; then
    mode="file-write"
    shift
elif [ "${1:-}" = "--selection-move" ]; then
    mode="selection-move"
    shift
elif [ "${1:-}" = "--performance" ]; then
    mode="performance"
    shift
fi
step=""
performance_count="$DEFAULT_PERFORMANCE_COUNT"
if [ "$mode" = "performance" ]; then
    [ "$#" -le 2 ] || die "usage : --performance [dossier] [nombre]"
    if [ "$#" -ge 1 ]; then
        last="${@: -1}"
        case "$last" in
            ""|*[!0-9]*) ;;
            *) performance_count="$last"; if [ "$#" -eq 2 ]; then set -- "$1"; else set --; fi ;;
        esac
    fi
    case "$performance_count" in
        ""|*[!0-9]*) die "le nombre de photos doit être un entier positif." ;;
    esac
    [ "$performance_count" -ge 1 ] && [ "$performance_count" -le "$MAXIMUM_PERFORMANCE_COUNT" ] \
        || die "refus : le nombre de photos doit être compris entre 1 et $MAXIMUM_PERFORMANCE_COUNT."
fi
if [ "$mode" = "selection-move" ]; then
    [ "$#" -ge 1 ] && [ "$#" -le 2 ] || die "usage : --selection-move [dossier] disparition"
    step="${@: -1}"
    case "$step" in
        disparition) ;;
        *) die "étape inconnue « $step » : disparition." ;;
    esac
    if [ "$#" -eq 2 ]; then set -- "$1"; else set --; fi
fi
if [ "$mode" = "compare-move" ]; then
    [ "$#" -ge 1 ] && [ "$#" -le 2 ] || die "usage : --compare-move [dossier] disparition|grandes"
    step="${@: -1}"
    case "$step" in
        disparition|grandes) ;;
        *) die "étape inconnue « $step » : disparition ou grandes." ;;
    esac
    if [ "$#" -eq 2 ]; then set -- "$1"; else set --; fi
fi
if [ "$mode" = "viewer-move" ]; then
    [ "$#" -ge 1 ] && [ "$#" -le 2 ] || die "usage : --viewer-move [dossier] disparition|grande"
    step="${@: -1}"
    case "$step" in
        disparition|grande) ;;
        *) die "étape inconnue « $step » : disparition ou grande." ;;
    esac
    if [ "$#" -eq 2 ]; then set -- "$1"; else set --; fi
fi
if [ "$mode" = "relocation-move" ]; then
    [ "$#" -ge 1 ] && [ "$#" -le 2 ] || die "usage : --relocation-move [dossier] rangement|remplacement|copie|retouche"
    step="${@: -1}"
    case "$step" in
        rangement|remplacement|copie|retouche) ;;
        *) die "étape inconnue « $step » : rangement, remplacement, copie ou retouche." ;;
    esac
    if [ "$#" -eq 2 ]; then set -- "$1"; else set --; fi
fi
[ "$#" -le 1 ] || die "un seul dossier attendu."
default="$DEFAULT_TARGET"
case "$mode" in
    people|people-refresh) default="$DEFAULT_PEOPLE_TARGET" ;;
    years|years-refresh) default="$DEFAULT_YEARS_TARGET" ;;
    relocation|relocation-move) default="$DEFAULT_RELOCATION_TARGET" ;;
    viewer|viewer-move) default="$DEFAULT_VIEWER_TARGET" ;;
    compare|compare-move) default="$DEFAULT_COMPARE_TARGET" ;;
    selection|selection-move) default="$DEFAULT_SELECTION_TARGET" ;;
    stars) default="$DEFAULT_STARS_TARGET" ;;
    file-write) default="$DEFAULT_FILE_WRITE_TARGET" ;;
    performance) default="$DEFAULT_PERFORMANCE_TARGET" ;;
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

if [ "$mode" = "create" ] || [ "$mode" = "people" ] || [ "$mode" = "years" ] || [ "$mode" = "relocation" ] || [ "$mode" = "viewer" ] || [ "$mode" = "compare" ] || [ "$mode" = "selection" ] || [ "$mode" = "stars" ] || [ "$mode" = "file-write" ] || [ "$mode" = "performance" ]; then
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
    elif [ "$mode" = "performance" ]; then
        if ! out="$(CULLING_EXPORT_PERFORMANCE="$target" CULLING_PERFORMANCE_COUNT="$performance_count" swift test --filter "PerformanceFixtureExportTests/testExportPerformanceFixturesWhenAskedTo" 2>&1)"; then
            echo "$out" | grep -E "error:|failed" >&2 || true
            die "la création a échoué."
        fi
    elif [ "$mode" = "stars" ]; then
        if ! out="$(CULLING_EXPORT_STARS="$target" swift test --filter "RatingFixtureExportTests/testExportStarFixturesWhenAskedTo" 2>&1)"; then
            echo "$out" | grep -E "error:|failed" >&2 || true
            die "la création a échoué."
        fi
    elif [ "$mode" = "file-write" ]; then
        if ! out="$(CULLING_EXPORT_FILE_WRITE="$target" swift test --filter "FileWriteFixtureExportTests/testExportFileWriteFixturesWhenAskedTo" 2>&1)"; then
            echo "$out" | grep -E "error:|failed" >&2 || true
            die "la création a échoué."
        fi
    elif [ "$mode" = "selection" ]; then
        if ! out="$(CULLING_EXPORT_SELECTION="$target" swift test --filter "SelectionFixtureExportTests/testExportSelectionFixturesWhenAskedTo" 2>&1)"; then
            echo "$out" | grep -E "error:|failed" >&2 || true
            die "la création a échoué."
        fi
    elif [ "$mode" = "compare" ]; then
        if ! out="$(CULLING_EXPORT_COMPARE="$target" swift test --filter "CompareFixtureExportTests/testExportCompareFixturesWhenAskedTo" 2>&1)"; then
            echo "$out" | grep -E "error:|failed" >&2 || true
            die "la création a échoué."
        fi
    elif [ "$mode" = "viewer" ]; then
        if ! out="$(CULLING_EXPORT_VIEWER="$target" swift test --filter "ViewerFixtureExportTests/testExportViewerFixturesWhenAskedTo" 2>&1)"; then
            echo "$out" | grep -E "error:|failed" >&2 || true
            die "la création a échoué."
        fi
    elif [ "$mode" = "relocation" ]; then
        if ! out="$(CULLING_EXPORT_RELOCATION="$target" swift test --filter "RelocationFixtureExportTests/testExportRelocationFixturesWhenAskedTo" 2>&1)"; then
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
    echo "$out" | grep -E "Fixtures écrites|Fixture sautée" || true
    [ -n "$(ls -A "$target" 2>/dev/null)" ] || die "la démonstration n'a pas été créée."
    count="$(find "$target" -type f | wc -l | tr -d ' ')"
    echo
    if [ "$mode" = "performance" ]; then
        echo "Démonstration prête : $target ($count fichiers, dont $performance_count photos et leurs sidecars)."
        echo "Dans la COPIE ISOLÉE de l'application : « Ajouter un dossier… », choisissez ce dossier, attendez la fin de la lecture,"
        echo "puis changez de vue (mot-clé, période, collection) et actualisez (⌘R). Voir specs/012-large-library-performance/quickstart.md."
        exit 0
    fi
    if [ "$mode" = "stars" ]; then
        echo "Démonstration prête : $target ($count fichiers)."
        echo "Dans la COPIE ISOLÉE de l'application : « Ajouter un dossier… », choisissez ce dossier, attendez la fin de la lecture."
        echo "note-06.jpg contient une étoile dans le fichier ; le catalogue n'a aucune note tant que vous n'en posez pas."
        echo "Voir specs/018-star-rating/quickstart.md. Ouvrir l'application : ./Scripts/run-app.sh"
        exit 0
    fi
    if [ "$mode" = "file-write" ]; then
        echo "Démonstration prête : $target ($count fichiers)."
        echo "Ouvrir ensuite avec ./Scripts/run-app.sh, puis « Ajouter un dossier… » et choisir CE dossier temporaire."
        echo "1. Attendre la fin de la lecture. Ne pas choisir une photothèque personnelle."
        echo "2. Sélectionner note-a-ecrire.jpg, poser 4 étoiles, puis « Autoriser l'écriture dans ce dossier » sur ce même dossier."
        echo "3. « Écrire dans le fichier ». La ligne dit « 4 étoiles écrites dans le fichier ». La décision ne change pas."
        echo "4. Changer la note de Culling pour 2. La ligne garde 4 étoiles écrites et signale que la note de Culling est différente."
        echo "5. « Annuler l'écriture » sur le fichier intact ramène « Note enregistrée dans Culling ». format-refuse.png reste refusé."
        exit 0
    fi
    if [ "$mode" = "selection" ]; then
        echo "Démonstration prête : $target ($count fichiers)."
        echo "Dans la COPIE ISOLÉE de l'application : « Ajouter un dossier… », choisissez ce dossier, attendez la fin de la lecture."
        echo "Sélectionnez plusieurs photos (⌘-clic, ⇧-clic, ⌘A). Étape à appliquer UNE fois, puis Actualiser (⌘R) :"
        echo "  Scripts/demo-library.sh --selection-move $target disparition   (supprime vue-37-a-supprimer.jpg)"
        exit 0
    fi
    if [ "$mode" = "compare" ]; then
        echo "Démonstration prête : $target ($count fichiers)."
        echo "Dans la COPIE ISOLÉE de l'application : « Ajouter un dossier… », choisissez ce dossier, attendez la fin de la lecture."
        echo "Sélectionnez prise-1a.jpg, appuyez sur C, sélectionnez prise-1b.jpg, appuyez sur C : la comparaison s'ouvre."
        echo "Étapes à appliquer UNE fois chacune, puis Actualiser (⌘R) :"
        echo "  Scripts/demo-library.sh --compare-move $target disparition   (supprime prise-5-a-supprimer.jpg)"
        echo "  Scripts/demo-library.sh --compare-move $target grandes       (ajoute grande-6a.png 48 Mpx et grande-6b.png 56 Mpx)"
        exit 0
    fi
    if [ "$mode" = "viewer" ]; then
        echo "Démonstration prête : $target ($count fichiers)."
        echo "Dans la COPIE ISOLÉE de l'application : « Ajouter un dossier… », choisissez ce dossier, attendez la fin de la lecture."
        echo "Ouvrez mire-3000x2000.png (Espace), puis Z pour le 100 %. Étapes à appliquer UNE fois chacune, puis Actualiser (⌘R) :"
        echo "  Scripts/demo-library.sh --viewer-move $target disparition   (supprime a-supprimer.jpg)"
        echo "  Scripts/demo-library.sh --viewer-move $target grande        (ajoute trop-grande-12000x9000.png, 108 Mpx)"
        exit 0
    fi
    if [ "$mode" = "relocation" ]; then
        echo "Démonstration prête : $target ($count fichiers : 20 photos, 2024/03 : 10, 2024/04 : 10)."
        echo "Dans la COPIE ISOLÉE de l'application : « Ajouter un dossier… », choisissez ce dossier, attendez la fin de la lecture,"
        echo "posez des décisions (P, X) sur plusieurs photos dont IMG_1001, IMG_1002, IMG_1003 et IMG_1011, rangez-en deux dans une"
        echo "collection, puis ACTUALISEZ UNE FOIS (⌘R) : c'est ce qui prend la référence des fichiers."
        echo "Puis : Scripts/demo-library.sh --relocation-move $target rangement, et Actualiser (⌘R)."
        echo "Livraison 2 : ajoutez aussi des décisions sur IMG_1015 et IMG_1018, puis les étapes « copie » et « retouche » (voir quickstart.md)."
        exit 0
    fi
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
elif [ "$mode" = "relocation-move" ]; then
    [ -d "$target" ] || die "refus : \"$target\" n'existe pas ; créez d'abord la démonstration."
    marker="$target/.culling-demo-fixtures"
    [ ! -L "$marker" ] && [ -f "$marker" ] || die "refus : \"$target\" n'est pas un dossier de démonstration créé par ce script (marqueur absent). Rien n'a été changé."
    IFS= read -r first_line < "$marker" || true
    case "$first_line" in
        "culling-demo-fixtures v1"*) ;;
        *) die "refus : le marqueur de \"$target\" n'est pas reconnu. Rien n'a été changé." ;;
    esac
    cd "$ROOT"
    if ! out="$(CULLING_RELOCATION_MOVE="$target" CULLING_RELOCATION_STEP="$step" swift test --filter "RelocationFixtureExportTests/testMoveRelocationFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:" >&2 || true
        die "refus : ce dossier n'est pas une démonstration intacte (étape déjà appliquée ?). Rien n'a été changé. Créez-en une nouvelle."
    fi
    echo "$out" | grep -E "Fixtures modifiées| - " || true
    echo "Modifications appliquées. Dans l'application : Actualiser (⌘R)."
elif [ "$mode" = "selection-move" ]; then
    [ -d "$target" ] || die "refus : \"$target\" n'existe pas ; créez d'abord la démonstration."
    marker="$target/.culling-demo-fixtures"
    [ ! -L "$marker" ] && [ -f "$marker" ] || die "refus : \"$target\" n'est pas un dossier de démonstration créé par ce script (marqueur absent). Rien n'a été changé."
    IFS= read -r first_line < "$marker" || true
    case "$first_line" in
        "culling-demo-fixtures v1"*) ;;
        *) die "refus : le marqueur de \"$target\" n'est pas reconnu. Rien n'a été changé." ;;
    esac
    cd "$ROOT"
    if ! out="$(CULLING_SELECTION_MOVE="$target" swift test --filter "SelectionFixtureExportTests/testMoveSelectionFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:" >&2 || true
        die "refus : ce dossier n'est pas une démonstration intacte (étape déjà appliquée ?). Rien n'a été changé. Créez-en une nouvelle."
    fi
    echo "$out" | grep -E "Fixtures modifiées| - " || true
    echo "Modifications appliquées. Dans l'application : Actualiser (⌘R)."
elif [ "$mode" = "compare-move" ]; then
    [ -d "$target" ] || die "refus : \"$target\" n'existe pas ; créez d'abord la démonstration."
    marker="$target/.culling-demo-fixtures"
    [ ! -L "$marker" ] && [ -f "$marker" ] || die "refus : \"$target\" n'est pas un dossier de démonstration créé par ce script (marqueur absent). Rien n'a été changé."
    IFS= read -r first_line < "$marker" || true
    case "$first_line" in
        "culling-demo-fixtures v1"*) ;;
        *) die "refus : le marqueur de \"$target\" n'est pas reconnu. Rien n'a été changé." ;;
    esac
    cd "$ROOT"
    if ! out="$(CULLING_COMPARE_MOVE="$target" CULLING_COMPARE_STEP="$step" swift test --filter "CompareFixtureExportTests/testMoveCompareFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:" >&2 || true
        die "refus : ce dossier n'est pas une démonstration intacte (étape déjà appliquée ?). Rien n'a été changé. Créez-en une nouvelle."
    fi
    echo "$out" | grep -E "Fixtures modifiées| - " || true
    echo "Modifications appliquées. Dans l'application : Actualiser (⌘R)."
elif [ "$mode" = "viewer-move" ]; then
    [ -d "$target" ] || die "refus : \"$target\" n'existe pas ; créez d'abord la démonstration."
    marker="$target/.culling-demo-fixtures"
    [ ! -L "$marker" ] && [ -f "$marker" ] || die "refus : \"$target\" n'est pas un dossier de démonstration créé par ce script (marqueur absent). Rien n'a été changé."
    IFS= read -r first_line < "$marker" || true
    case "$first_line" in
        "culling-demo-fixtures v1"*) ;;
        *) die "refus : le marqueur de \"$target\" n'est pas reconnu. Rien n'a été changé." ;;
    esac
    cd "$ROOT"
    if ! out="$(CULLING_VIEWER_MOVE="$target" CULLING_VIEWER_STEP="$step" swift test --filter "ViewerFixtureExportTests/testMoveViewerFixturesWhenAskedTo" 2>&1)"; then
        echo "$out" | grep -E "error:" >&2 || true
        die "refus : ce dossier n'est pas une démonstration intacte (étape déjà appliquée ?). Rien n'a été changé. Créez-en une nouvelle."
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
