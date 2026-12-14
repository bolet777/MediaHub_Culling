#!/bin/bash
# Installe une copie Release de MediaHubCulling.
#
#   ./Scripts/install-app.sh
#       compile en Release, assemble le bundle et le place dans
#       /Applications/MediaHubCulling.app.
#   ./Scripts/install-app.sh --destination <dossier>
#       place le bundle dans <dossier>/MediaHubCulling.app.
#
# Seul ce bundle est remplacé. Le conteneur sandbox, le catalogue, les
# signets et les préférences ne sont ni supprimés ni réinitialisés.
# L'identifiant reste com.mediahub.MediaHubCulling : l'application installée
# retrouve le même conteneur que la copie de développement.
#
# La compilation est faite avant d'arrêter quoi que ce soit. Si elle échoue,
# la copie déjà installée reste, et elle n'est pas quittée.
#
# Une version déjà présente est mise de côté dans
# MediaHubCulling.app.previous, dans le même dossier. Ce fichier est un
# ancien bundle, pas le catalogue. Il est retiré seulement après la mise en
# place. Si la mise en place échoue, l'ancien bundle est remis.
#
# Si cette copie installée tourne et écrit dans son catalogue, le script
# s'arrête : rien n'est quitté, rien n'est remplacé. Sinon on lui demande de
# quitter, puis SIGTERM. Jamais d'arrêt forcé. Si elle reste, l'ancien bundle
# reste en place. L'application de développement (.build/app) n'est pas visée.
#
# ./Scripts/run-app.sh n'est pas ce chemin : il reste le lancement de
# développement et n'écrit rien dans /Applications.
set -euo pipefail

APP_NAME="MediaHubCulling"
BUNDLE_ID="com.mediahub.MediaHubCulling"
DEFAULT_DESTINATION="/Applications"

usage() {
    printf '%s\n' "Usage : ./Scripts/install-app.sh [--destination <dossier>]"
    printf '%s\n' "Compile en Release et installe ${APP_NAME}.app."
    printf '%s\n' "Sans --destination, le dossier est ${DEFAULT_DESTINATION}."
    printf '%s\n' "Le conteneur, le catalogue et les préférences ne sont pas modifiés."
}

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
# modifie aucune ligne. Un catalogue absent n'est pas une écriture, et ce
# contrôle ne crée pas le fichier.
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

is_user_data_path() {
    case "$1" in
        *"/Library/Containers/"*|*"Library/Containers"|*"/Library/Application Support/"*|*"Library/Application Support"|*"/Library/Preferences/"*|*"Library/Preferences"|*"/Library/Caches/"*|*"Library/Caches"*)
            return 0
            ;;
    esac
    return 1
}

# Écrit sur stdout le chemin absolu du bundle de destination.
prepare_destination() {
    local root="$1"
    local raw="$2"
    local root_phys resolved app
    if [ -z "$raw" ] || [ ! -d "$raw" ]; then
        echo "install-app.sh : le dossier de destination n'existe pas : ${raw:-<vide>}" >&2
        return 1
    fi
    root_phys="$(cd "$root" && pwd -P)"
    resolved="$(cd "$raw" && pwd -P)" || {
        echo "install-app.sh : le dossier de destination n'existe pas : $raw" >&2
        return 1
    }
    case "$resolved/" in
        "$root_phys/"*)
            echo "install-app.sh : refus, la destination est dans le dépôt ($resolved)." >&2
            echo "L'application de développement se construit avec ./Scripts/run-app.sh." >&2
            return 1
            ;;
    esac
    app="$resolved/$APP_NAME.app"
    if is_user_data_path "$app"; then
        echo "install-app.sh : refus, la destination est un dossier de données de l'utilisateur ($resolved)." >&2
        return 1
    fi
    if [ -L "$app" ]; then
        echo "install-app.sh : refus, $app est un lien symbolique. Rien n'a été remplacé." >&2
        return 1
    fi
    if [ -e "$app" ] && [ ! -d "$app" ]; then
        echo "install-app.sh : $app existe et n'est pas un bundle. Rien n'a été remplacé." >&2
        return 1
    fi
    if [ ! -w "$resolved" ]; then
        echo "install-app.sh : pas le droit d'écrire dans $resolved." >&2
        echo "Choisissez un autre dossier : ./Scripts/install-app.sh --destination <dossier>" >&2
        return 1
    fi
    printf '%s\n' "$app"
}

signing_identity() {
    local existing="$1"
    local auth sig fallback
    if [ -n "$existing" ] && [ -d "$existing" ]; then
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

xml_text() {
    local value="$1"
    value=${value//&/&amp;}
    value=${value//</&lt;}
    value=${value//>/&gt;}
    printf '%s\n' "$value"
}

# Copie le bundle assemblé à la place de l'ancien. Ne supprime que
# MediaHubCulling.app, MediaHubCulling.app.incoming et
# MediaHubCulling.app.previous dans le dossier de destination.
replace_bundle() {
    local stage="$1"
    local dest="$2"
    local parent backup incoming name
    name="$(basename "$dest")"
    if [ "$name" != "$APP_NAME.app" ] || [ "$(basename "$stage")" != "$APP_NAME.app" ]; then
        echo "install-app.sh : refus, le bundle doit s'appeler ${APP_NAME}.app." >&2
        return 1
    fi
    if [ -L "$stage" ] || [ -L "$dest" ]; then
        echo "install-app.sh : refus, le bundle est un lien symbolique. Rien n'a été remplacé." >&2
        return 1
    fi
    if [ ! -d "$stage" ]; then
        echo "install-app.sh : la copie assemblée est absente. Rien n'a été remplacé." >&2
        return 1
    fi
    parent="$(cd "$(dirname "$dest")" && pwd -P)"
    dest="$parent/$name"
    backup="$parent/${APP_NAME}.app.previous"
    incoming="$parent/${APP_NAME}.app.incoming"
    if is_user_data_path "$dest"; then
        echo "install-app.sh : refus, la destination est un dossier de données de l'utilisateur." >&2
        return 1
    fi
    if [ -L "$backup" ] || [ -L "$incoming" ]; then
        echo "install-app.sh : refus, un fichier auxiliaire du remplacement est un lien symbolique." >&2
        return 1
    fi
    rm -rf "$incoming"
    if ! ditto "$stage" "$incoming"; then
        rm -rf "$incoming"
        echo "install-app.sh : la copie du bundle a échoué. L'installation déjà présente est restée." >&2
        return 1
    fi
    if [ -d "$dest" ]; then
        rm -rf "$backup"
        if ! mv "$dest" "$backup"; then
            rm -rf "$incoming"
            echo "install-app.sh : l'ancienne copie n'a pas pu être mise de côté. Elle est restée en place." >&2
            return 1
        fi
    fi
    if [ -e "$dest" ]; then
        rm -rf "$incoming"
        if [ -d "$backup" ]; then
            mv "$backup" "$dest"
        fi
        echo "install-app.sh : la destination est encore occupée. L'ancienne copie a été remise si elle était encore là." >&2
        return 1
    fi
    if ! mv "$incoming" "$dest"; then
        rm -rf "$dest"
        if [ -d "$backup" ] && [ ! -e "$dest" ]; then
            mv "$backup" "$dest"
        fi
        echo "install-app.sh : le remplacement a échoué. L'ancienne copie a été remise si elle était encore là." >&2
        return 1
    fi
    rm -rf "$backup"
}

# 0 si aucune copie de ce bundle ne tourne, ou si elle s'est arrêtée.
# 1 si elle écrit, ou si elle reste. Le catalogue passé est seulement lu.
quit_running_copy() {
    local app_path="$1"
    local catalog="$2"
    local binary pids i osa
    binary="$app_path/Contents/MacOS/$APP_NAME"
    pids="$(app_pids "$binary" | tr '\n' ' ')"
    if [ -z "${pids// /}" ]; then
        return 0
    fi
    if catalog_write_in_progress "$catalog"; then
        echo "install-app.sh : l'application installée écrit dans son catalogue. Elle n'a pas été quittée et le bundle n'a pas été remplacé." >&2
        echo "Catalogue : $catalog" >&2
        return 1
    fi
    osascript -e "tell application \"$app_path\" to quit" >/dev/null 2>&1 &
    osa=$!
    i=0
    while [ "$i" -lt 3 ]; do
        if ! kill -0 "$osa" 2>/dev/null; then
            break
        fi
        sleep 1
        i=$((i + 1))
    done
    if kill -0 "$osa" 2>/dev/null; then
        kill -TERM "$osa" 2>/dev/null || true
    fi
    wait "$osa" 2>/dev/null || true
    i=0
    while [ "$i" -lt 8 ]; do
        [ -z "$(app_pids "$binary")" ] && break
        sleep 1
        i=$((i + 1))
    done
    pids="$(app_pids "$binary" | tr '\n' ' ')"
    if [ -n "${pids// /}" ]; then
        # shellcheck disable=SC2086
        if ! signal_term_and_wait 8 $pids; then
            echo "install-app.sh : l'application ne s'est pas arrêtée. Aucun arrêt forcé. Le bundle n'a pas été remplacé." >&2
            return 1
        fi
    fi
    if [ -n "$(app_pids "$binary")" ]; then
        echo "install-app.sh : une instance est encore là. Le bundle n'a pas été remplacé." >&2
        return 1
    fi
    return 0
}

main() {
    local root destination="" seen_destination=0 arg
    local dest_app reference_app identity old_team new_team reference
    local binary stage_root stage_app catalog dev_app xml_reference config_dir
    root="$(cd "$(dirname "$0")/.." && pwd -P)"

    while [ "$#" -gt 0 ]; do
        arg="$1"
        case "$arg" in
            --help|-h)
                usage
                exit 0
                ;;
            --destination)
                if [ "$seen_destination" -eq 1 ]; then
                    echo "install-app.sh : --destination est déjà donné." >&2
                    usage >&2
                    exit 1
                fi
                shift
                if [ "$#" -eq 0 ] || [ -z "${1:-}" ]; then
                    echo "install-app.sh : --destination attend un dossier." >&2
                    usage >&2
                    exit 1
                fi
                destination="$1"
                seen_destination=1
                shift
                ;;
            *)
                echo "install-app.sh : argument inconnu : $arg" >&2
                usage >&2
                exit 1
                ;;
        esac
    done

    if [ "$seen_destination" -eq 0 ]; then
        destination="$DEFAULT_DESTINATION"
    fi
    if [ -n "${CULLING_CONFIGURATION:-}" ] && [ "$CULLING_CONFIGURATION" != "release" ]; then
        echo "CULLING_CONFIGURATION est ignoré. Cette commande compile en Release." >&2
    fi
    if [ -n "${CULLING_BUNDLE_ID:-}" ]; then
        echo "CULLING_BUNDLE_ID est ignoré. L'identifiant installé reste ${BUNDLE_ID}." >&2
    fi

    # Bash 3.2 (macOS) n'arrête pas le script sur une substitution qui échoue.
    if ! dest_app="$(prepare_destination "$root" "$destination")"; then
        exit 1
    fi

    if ! command -v swift >/dev/null 2>&1; then
        echo "install-app.sh : swift est introuvable. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    if ! command -v ditto >/dev/null 2>&1; then
        echo "install-app.sh : ditto est introuvable. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi

    cd "$root"
    if ! swift build -c release --product "$APP_NAME"; then
        echo "install-app.sh : la compilation Release a échoué. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    build_bin="$(swift build -c release --show-bin-path)"
    binary="$build_bin/$APP_NAME"
    config_dir="$(basename "$(dirname "$binary")" | tr '[:upper:]' '[:lower:]')"
    if [ "$config_dir" != "release" ]; then
        echo "install-app.sh : le binaire n'est pas celui de la configuration Release : $binary" >&2
        echo "Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    if [ ! -x "$binary" ]; then
        echo "install-app.sh : le binaire Release est absent. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    if ! "$root/Scripts/build-icon.sh"; then
        echo "install-app.sh : l'icône n'a pas pu être construite. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    if [ ! -f "$root/Resources/AppIcon/MediaHubCulling.icns" ]; then
        echo "install-app.sh : l'icône assemblée est absente. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    reference="$(build_reference)"
    xml_reference="$(xml_text "$reference")"

    if ! stage_root="$(mktemp -d "${TMPDIR:-/tmp}/culling-install.XXXXXX")"; then
        echo "install-app.sh : le dossier temporaire n'a pas pu être créé. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    trap 'if [ -n "${stage_root:-}" ] && [ -d "$stage_root" ]; then rm -rf "$stage_root"; fi' EXIT
    stage_app="$stage_root/$APP_NAME.app"
    mkdir -p "$stage_app/Contents/MacOS" "$stage_app/Contents/Resources"
    cp "$binary" "$stage_app/Contents/MacOS/$APP_NAME"
    chmod +x "$stage_app/Contents/MacOS/$APP_NAME"
    if ! cmp -s "$binary" "$stage_app/Contents/MacOS/$APP_NAME"; then
        echo "install-app.sh : la copie assemblée n'est pas le binaire Release. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    cp "$root/Resources/AppIcon/MediaHubCulling.icns" "$stage_app/Contents/Resources/MediaHubCulling.icns"
    cat > "$stage_app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>MediaHubCulling</string>
    <key>CFBundleDevelopmentRegion</key><string>fr</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>fr</string>
        <string>en</string>
    </array>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CullingBuildReference</key><string>$xml_reference</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSRequiresAquaSystemAppearance</key><true/>
</dict>
</plist>
PLIST
    if ! plutil -lint "$stage_app/Contents/Info.plist" >/dev/null; then
        echo "install-app.sh : Info.plist est illisible. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi

    if ! CULLING_BUILD_BIN="$build_bin" "$root/Scripts/embed-localization-bundle.sh" "$stage_app"; then
        echo "install-app.sh : la copie du catalogue de localisation a échoué. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi

    if ! "$root/Scripts/embed-semantic-model.sh" "$stage_app" "$reference" "$dest_app"; then
        echo "install-app.sh : l'embarquement du modèle sémantique a échoué. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi

    dev_app="$root/.build/app/$APP_NAME.app"
    if [ -d "$dest_app" ]; then
        reference_app="$dest_app"
    elif [ -d "$dev_app" ] && [ ! -L "$dev_app" ]; then
        reference_app="$dev_app"
    else
        reference_app=""
    fi
    identity="$(signing_identity "$reference_app")"
    if ! codesign --force --sign "$identity" \
        --entitlements "$root/Config/MediaHubCulling.entitlements" \
        --options runtime "$stage_app"; then
        echo "install-app.sh : la signature a échoué. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    if ! codesign --verify --strict "$stage_app"; then
        echo "install-app.sh : la signature ne se vérifie pas. Rien n'a été quitté ni remplacé." >&2
        exit 1
    fi
    if [ -d "$dest_app" ]; then
        old_team="$(team_of "$dest_app")"
        new_team="$(team_of "$stage_app")"
        if [ -n "$old_team" ] && [ "$old_team" != "not set" ] && [ "$old_team" != "$new_team" ]; then
            echo "install-app.sh : la signature n'a pas la même équipe ($new_team / $old_team). Rien n'a été quitté ni remplacé." >&2
            exit 1
        fi
    fi

    catalog="$(catalog_path_for_bundle "$BUNDLE_ID")"
    if ! quit_running_copy "$dest_app" "$catalog"; then
        exit 1
    fi
    if ! replace_bundle "$stage_app" "$dest_app"; then
        exit 1
    fi
    if ! codesign --verify --strict "$dest_app"; then
        echo "install-app.sh : le bundle installé ne se vérifie pas : $dest_app" >&2
        exit 1
    fi
    if ! cmp -s "$stage_app/Contents/MacOS/$APP_NAME" "$dest_app/Contents/MacOS/$APP_NAME"; then
        echo "install-app.sh : le binaire installé diffère de la copie signée : $dest_app" >&2
        exit 1
    fi

    echo "Configuration : release"
    echo "Référence : $reference"
    echo "Signature : ${identity/#-/ad hoc}"
    echo "Identifiant : $BUNDLE_ID"
    echo "Installée : $dest_app"
    echo "Catalogue laissé en place : $catalog"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
