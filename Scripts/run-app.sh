#!/bin/bash
# Construit et lance l'application de développement.
#
#   ./Scripts/run-app.sh
#
# Copie : .build/app/MediaHubCulling.app
# Identifiant : com.mediahub.MediaHubCulling
# Catalogue : conteneur sandbox de cet identifiant, jamais réinitialisé.
# Rien n'est installé dans /Applications. Aucun autre catalogue n'est fusionné.
#
# La compilation est faite avant d'arrêter quoi que ce soit. Si elle échoue,
# l'instance en cours reste. Si cette instance écrit dans son catalogue, elle
# n'est pas arrêtée. L'arrêt est une demande de quitter, jamais un arrêt forcé.
#
#   ./Scripts/run-app.sh --build
#       construit sans lancer, et ne remplace pas le bundle si l'application tourne.
#   ./Scripts/run-app.sh --isolated
#       reconstruit seulement .build/app-test (essais automatisés). Ne lance rien
#       et ne touche pas à l'application de développement.
#
# CULLING_FORCE_LANGUAGE=en (build Debug seulement) force la langue d'affichage
# pour prévisualiser le catalogue anglais sans livrer en ; voir Tests/README.md.
#
# CULLING_BUNDLE_ID et CULLING_SIGN_IDENTITY sont ignorés : une variable
# restante ne change ni la copie, ni la signature, ni le catalogue.
#
# L'icône vient de Resources/AppIcon/MediaHubCulling.icns. Le dessin
# transparent reste Resources/AppIcon/MediaHubCulling-diaphragme.png ;
# ./Scripts/build-icon.sh y ajoute le fond bronze, puis ce script copie
# l'icns dans Contents/Resources avant la signature.
set -euo pipefail

HABITUAL_BUNDLE_ID="com.mediahub.MediaHubCulling"
ISOLATED_BUNDLE_ID="com.mediahub.MediaHubCulling.test"

# Pids dont la commande est exactement ce binaire.
app_pids() {
    local needle="$1"
    local line pid command
    ps -ax -o pid=,command= | while IFS= read -r line; do
        line="${line#"${line%%[![:space:]]*}"}"
        [ -n "$line" ] || continue
        pid="${line%% *}"
        command="${line#"${pid}"}"
        command="${command#"${command%%[![:space:]]*}"}"
        case "$command" in
            "$needle"|"$needle "*) printf '%s\n' "$pid" ;;
        esac
    done
}

catalog_path_for_bundle() {
    printf '%s\n' "$HOME/Library/Containers/$1/Data/Library/Application Support/MediaHubCulling/catalog.sqlite"
}

# 0 si une écriture est en cours. Une transaction vide prise puis annulée ne
# modifie aucune ligne. Un catalogue absent n'est pas une écriture.
catalog_write_in_progress() {
    local db="$1"
    local before after
    [ -f "$db" ] || return 1
    if [ -f "${db}-wal" ]; then
        before=$(stat -f %z "${db}-wal")
        sleep 0.4
        after=$(stat -f %z "${db}-wal")
        if [ "$before" != "$after" ]; then
            return 0
        fi
    fi
    if ! command -v sqlite3 >/dev/null 2>&1; then
        return 0
    fi
    if sqlite3 "$db" "PRAGMA busy_timeout=0; BEGIN IMMEDIATE; ROLLBACK;" >/dev/null 2>&1; then
        return 1
    fi
    return 0
}

# Demande TERM et attend. Ne envoie jamais SIGKILL. 0 si tous les pids ont disparu.
signal_term_and_wait() {
    local seconds="$1"
    shift
    local pid alive i
    [ "$#" -gt 0 ] || return 0
    for pid in "$@"; do
        kill -TERM "$pid" 2>/dev/null || true
    done
    i=0
    while [ "$i" -lt "$seconds" ]; do
        alive=0
        for pid in "$@"; do
            if kill -0 "$pid" 2>/dev/null; then
                alive=1
            fi
        done
        [ "$alive" -eq 0 ] && return 0
        sleep 1
        i=$((i + 1))
    done
    return 1
}

assert_under_build() {
    local root="$1"
    local path="$2"
    case "$path" in
        "$root/.build/"*) ;;
        *)
            echo "run-app.sh : refus, chemin hors .build : $path" >&2
            exit 1
            ;;
    esac
}

signing_identity() {
    local existing="$1"
    local auth sig fallback
    if [ -d "$existing" ]; then
        auth=$(codesign -dvv "$existing" 2>&1 | sed -n 's/^Authority=//p' | head -n 1 || true)
        if [ -n "$auth" ] && security find-identity -v -p codesigning 2>/dev/null | grep -F "$auth" >/dev/null; then
            printf '%s\n' "$auth"
            return
        fi
        sig=$(codesign -dvv "$existing" 2>&1 | sed -n 's/^Signature=//p' | head -n 1 || true)
        if [ "$sig" = "adhoc" ] || [ -z "$auth" ]; then
            printf '%s\n' "-"
            return
        fi
    fi
    fallback=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1 || true)
    if [ -n "$fallback" ]; then
        printf '%s\n' "$fallback"
        return
    fi
    printf '%s\n' "-"
}

team_of() {
    codesign -dvv "$1" 2>&1 | sed -n 's/^TeamIdentifier=//p' | head -n 1 || true
}

build_reference() {
    local rev dirty
    rev=$(git rev-parse --short HEAD 2>/dev/null || true)
    if [ -z "$rev" ]; then
        printf '%s\n' "indisponible"
        return
    fi
    dirty=$(git status --porcelain 2>/dev/null || true)
    if [ -n "$dirty" ]; then
        printf '%s\n' "$rev (modifications non commitées)"
    else
        printf '%s\n' "$rev"
    fi
}

install_bundle() {
    local root="$1"
    local stage_app="$2"
    local dest="$3"
    local parent backup
    assert_under_build "$root" "$stage_app"
    assert_under_build "$root" "$dest"
    if [ -L "$stage_app" ] || [ -L "$dest" ]; then
        echo "run-app.sh : refus, le bundle est un lien symbolique." >&2
        return 1
    fi
    parent=$(dirname "$dest")
    backup="$parent/$(basename "$dest").previous"
    assert_under_build "$root" "$backup"
    if [ ! -d "$parent" ]; then
        mkdir -p "$parent" || {
            echo "run-app.sh : le dossier de destination n'a pas pu être créé." >&2
            return 1
        }
    fi
    rm -rf "$backup"
    if [ -d "$dest" ]; then
        mv "$dest" "$backup"
    fi
    if ! mv "$stage_app" "$dest"; then
        if [ -d "$backup" ] && [ ! -d "$dest" ]; then
            mv "$backup" "$dest"
        fi
        echo "run-app.sh : le remplacement a échoué. L'ancienne copie a été remise si elle était encore là." >&2
        return 1
    fi
    rm -rf "$backup"
}

main() {
    local root launch isolated bundle_id app_dir app_name config binary
    local stage_root stage_app identity old_team new_team reference
    local catalog pids pid mapped disk i
    root="$(cd "$(dirname "$0")/.." && pwd)"
    cd "$root"

    launch=1
    isolated=0
    for arg in "$@"; do
        case "$arg" in
            --build) launch=0 ;;
            --isolated) isolated=1; launch=0 ;;
            *)
                echo "run-app.sh : argument inconnu : $arg" >&2
                echo "Usage : ./Scripts/run-app.sh" >&2
                exit 1
                ;;
        esac
    done

    if [ -n "${CULLING_BUNDLE_ID:-}" ]; then
        echo "CULLING_BUNDLE_ID est ignoré. Cette commande utilise l'application de développement." >&2
    fi
    if [ -n "${CULLING_SIGN_IDENTITY:-}" ]; then
        echo "CULLING_SIGN_IDENTITY est ignoré. La signature déjà portée par la copie est conservée." >&2
    fi

    app_name="MediaHubCulling"
    config="${CULLING_CONFIGURATION:-debug}"
    if [ "$isolated" -eq 1 ]; then
        bundle_id="$ISOLATED_BUNDLE_ID"
        app_dir="$root/.build/app-test/$app_name.app"
    else
        bundle_id="$HABITUAL_BUNDLE_ID"
        app_dir="$root/.build/app/$app_name.app"
    fi
    assert_under_build "$root" "$app_dir"
    if [ -L "$app_dir" ]; then
        echo "run-app.sh : refus, $app_dir est un lien symbolique." >&2
        exit 1
    fi

    if ! swift build -c "$config" --product "$app_name"; then
        echo "run-app.sh : la compilation a échoué. L'application en cours n'a pas été quittée ni remplacée." >&2
        exit 1
    fi
    build_bin="$(swift build -c "$config" --show-bin-path)"
    binary="$build_bin/$app_name"
    [ -x "$binary" ] || {
        echo "run-app.sh : le binaire compilé est absent. Rien n'a été remplacé." >&2
        exit 1
    }
    if ! "$root/Scripts/build-icon.sh"; then
        echo "run-app.sh : l'icône n'a pas pu être construite. L'application en cours n'a pas été quittée ni remplacée." >&2
        exit 1
    fi
    reference="$(build_reference)"
    # shellcheck source=Scripts/app-version.sh
    source "$root/Scripts/app-version.sh"
    if ! read_app_version "$root"; then
        echo "run-app.sh : version illisible. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi

    STAGE_ROOT=$(mktemp -d "$root/.build/stage.XXXXXX")
    trap 'if [ -n "${STAGE_ROOT:-}" ] && [ -d "$STAGE_ROOT" ]; then rm -rf "$STAGE_ROOT"; fi' EXIT
    stage_root="$STAGE_ROOT"
    stage_app="$stage_root/$app_name.app"
    mkdir -p "$stage_app/Contents/MacOS" "$stage_app/Contents/Resources"
    cp "$binary" "$stage_app/Contents/MacOS/$app_name"
    cp "$root/Resources/AppIcon/MediaHubCulling.icns" "$stage_app/Contents/Resources/MediaHubCulling.icns"
    cat > "$stage_app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$app_name</string>
    <key>CFBundleDisplayName</key><string>$app_name</string>
    <key>CFBundleIdentifier</key><string>$bundle_id</string>
    <key>CFBundleExecutable</key><string>$app_name</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>MediaHubCulling</string>
    <key>CFBundleDevelopmentRegion</key><string>fr</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>fr</string>
        <string>en</string>
    </array>
    <key>CFBundleShortVersionString</key><string>$APP_MARKETING_VERSION</string>
    <key>CFBundleVersion</key><string>$APP_BUILD_NUMBER</string>
    <key>CullingBuildReference</key><string>$reference</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSRequiresAquaSystemAppearance</key><true/>
</dict>
</plist>
PLIST

    if [ "$isolated" -eq 1 ]; then
        export CULLING_SKIP_EMBED_SEMANTIC_MODEL=1
    else
        unset CULLING_SKIP_EMBED_SEMANTIC_MODEL
    fi
    if ! CULLING_BUILD_BIN="$build_bin" "$root/Scripts/embed-localization-bundle.sh" "$stage_app"; then
        echo "run-app.sh : la copie du catalogue de localisation a échoué. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi

    if ! "$root/Scripts/embed-semantic-model.sh" "$stage_app" "$reference" "$app_dir"; then
        echo "run-app.sh : l'embarquement du modèle sémantique a échoué. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi

    identity="$(signing_identity "$app_dir")"
    codesign --force --sign "$identity" \
        --entitlements "$root/Config/MediaHubCulling.entitlements" \
        --options runtime "$stage_app"
    codesign --verify --strict "$stage_app"

    if [ -d "$app_dir" ]; then
        old_team="$(team_of "$app_dir")"
        new_team="$(team_of "$stage_app")"
        if [ -n "$old_team" ] && [ "$old_team" != "not set" ] && [ "$old_team" != "$new_team" ]; then
            rm -rf "$stage_root"
            echo "run-app.sh : la signature n'a pas la même équipe ($new_team / $old_team). Rien n'a été quitté ni remplacé." >&2
            exit 1
        fi
    fi

    pids="$(app_pids "$app_dir/Contents/MacOS/$app_name" | tr '\n' ' ')"
    catalog="$(catalog_path_for_bundle "$bundle_id")"
    if [ -n "${pids// /}" ]; then
        if catalog_write_in_progress "$catalog"; then
            rm -rf "$stage_root"
            echo "run-app.sh : l'application écrit dans son catalogue. Elle n'a pas été quittée." >&2
            echo "Catalogue : $catalog" >&2
            exit 1
        fi
        if [ "$launch" -eq 0 ]; then
            rm -rf "$stage_root"
            echo "run-app.sh : l'application tourne. Le bundle n'a pas été remplacé et elle n'a pas été quittée." >&2
            echo "Pour ouvrir le code actuel : ./Scripts/run-app.sh" >&2
            exit 1
        fi
        osascript -e "tell application id \"$bundle_id\" to quit" >/dev/null 2>&1 || true
        i=0
        while [ "$i" -lt 8 ]; do
            [ -z "$(app_pids "$app_dir/Contents/MacOS/$app_name")" ] && break
            sleep 1
            i=$((i + 1))
        done
        pids="$(app_pids "$app_dir/Contents/MacOS/$app_name" | tr '\n' ' ')"
        if [ -n "${pids// /}" ]; then
            # shellcheck disable=SC2086
            if ! signal_term_and_wait 8 $pids; then
                rm -rf "$stage_root"
                echo "run-app.sh : l'application ne s'est pas arrêtée. Aucun arrêt forcé. Le bundle n'a pas été remplacé." >&2
                exit 1
            fi
        fi
        if [ -n "$(app_pids "$app_dir/Contents/MacOS/$app_name")" ]; then
            rm -rf "$stage_root"
            echo "run-app.sh : une instance est encore là. Le bundle n'a pas été remplacé." >&2
            exit 1
        fi
    fi

    if ! install_bundle "$root" "$stage_app" "$app_dir"; then
        exit 1
    fi
    rm -rf "$stage_root"
    STAGE_ROOT=""

    echo "Référence : $reference"
    echo "Signature : ${identity/#-/ad hoc}"
    echo "Identifiant : $bundle_id"
    echo "Catalogue : $catalog"
    if [ "$launch" -eq 0 ]; then
        echo "Construite : $app_dir"
        exit 0
    fi

    config_lc="$(printf '%s' "$config" | tr '[:upper:]' '[:lower:]')"
    if [ -n "${CULLING_FORCE_LANGUAGE:-}" ]; then
        if [ "$config_lc" = "release" ]; then
            echo "run-app.sh : CULLING_FORCE_LANGUAGE est ignorée en configuration Release." >&2
            open "$app_dir"
        else
            open --env CULLING_FORCE_LANGUAGE="$CULLING_FORCE_LANGUAGE" "$app_dir"
        fi
    else
        open "$app_dir"
    fi
    pid=""
    i=0
    while [ "$i" -lt 20 ]; do
        pid="$(app_pids "$app_dir/Contents/MacOS/$app_name" | tr '\n' ' ')"
        [ -n "${pid// /}" ] && break
        sleep 0.25
        i=$((i + 1))
    done
    if [ -z "${pid// /}" ]; then
        echo "run-app.sh : le bundle a été remplacé mais le processus n'est pas apparu : $app_dir" >&2
        exit 1
    fi
    disk=$(stat -f %i "$app_dir/Contents/MacOS/$app_name")
    for pid in $pid; do
        mapped=$(lsof -p "$pid" -a -d txt -F i 2>/dev/null | sed -n 's/^i//p' | head -n 1 || true)
        if [ -n "$mapped" ] && [ "$mapped" != "$disk" ]; then
            echo "run-app.sh : le processus $pid n'est pas le bundle reconstruit." >&2
            echo "Attendu : $app_dir" >&2
            exit 1
        fi
    done
    echo "Lancée : $app_dir"
    echo "Processus : $pid"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
