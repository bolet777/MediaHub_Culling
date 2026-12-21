#!/bin/bash
# Compile en Release et assemble MediaHubCulling.app, sans le signer.
#
#   ./Scripts/assemble-app.sh
#       produit dist/MediaHubCulling.app (remplace celui déjà dans dist/).
#   ./Scripts/assemble-app.sh --output <dossier>
#       produit <dossier>/MediaHubCulling.app. Hors de dist/, le bundle ne doit
#       pas déjà exister : rien n'est remplacé ailleurs que dans dist/.
#   ./Scripts/assemble-app.sh --reuse-from <app>
#       reclone le paquet sémantique de <app> s'il a la même empreinte.
#
# Contenu : binaire Release, icône, Info.plist (version lue dans
# Config/version.env), catalogue de localisation, paquet sémantique et licences
# (Contents/Resources/Licenses). La signature est faite par l'appelant :
# ./Scripts/install-app.sh (copie locale) ou ./publish.sh (Developer ID).
# Rien n'est installé, rien n'est quitté, aucun catalogue n'est lu.
set -euo pipefail

APP_NAME="MediaHubCulling"
BUNDLE_ID="com.mediahub.MediaHubCulling"

usage() {
    printf '%s\n' "Usage : ./Scripts/assemble-app.sh [--output <dossier>] [--reuse-from <app>]"
    printf '%s\n' "Compile en Release et assemble ${APP_NAME}.app sans le signer."
    printf '%s\n' "Sans --output, le bundle est dist/${APP_NAME}.app."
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

# Chaque dépendance de Package.resolved doit avoir son texte de licence.
check_third_party_licenses() {
    local root="$1"
    local dir="$root/Resources/Licenses/ThirdParty"
    local dependency missing=0 names
    names="$(ls "$dir" 2>/dev/null | tr '[:upper:]' '[:lower:]')"
    for dependency in $(sed -n 's/.*"identity" *: *"\([^"]*\)".*/\1/p' "$root/Package.resolved"); do
        if ! printf '%s\n' "$names" | grep -F -x -q "${dependency}-license.txt"; then
            echo "assemble-app.sh : licence absente pour la dépendance $dependency (attendu : Resources/Licenses/ThirdParty/<nom>-LICENSE.txt)." >&2
            missing=1
        fi
    done
    return "$missing"
}

copy_licenses() {
    local root="$1"
    local app="$2"
    local dest="$app/Contents/Resources/Licenses"
    mkdir -p "$dest"
    ditto "$root/Resources/Licenses" "$dest"
    cp "$root/LICENSE" "$dest/MediaHubCulling-LICENSE.txt"
    cp "$root/Resources/Pillow-LICENSE.txt" "$dest/Pillow-LICENSE.txt"
    cp "$root/Resources/NOTICE-SemanticIndexing.txt" "$dest/NOTICE-SemanticIndexing.txt"
}

main() {
    local root output="" reuse_from="" arg out_dir app replace_allowed=0
    local build_bin binary config_dir reference xml_reference
    root="$(cd "$(dirname "$0")/.." && pwd -P)"

    while [ "$#" -gt 0 ]; do
        arg="$1"
        case "$arg" in
            --help|-h)
                usage
                exit 0
                ;;
            --output|--reuse-from)
                shift
                if [ "$#" -eq 0 ] || [ -z "${1:-}" ]; then
                    echo "assemble-app.sh : $arg attend un chemin." >&2
                    usage >&2
                    exit 1
                fi
                if [ "$arg" = "--output" ]; then output="$1"; else reuse_from="$1"; fi
                shift
                ;;
            *)
                echo "assemble-app.sh : argument inconnu : $arg" >&2
                usage >&2
                exit 1
                ;;
        esac
    done

    # shellcheck source=Scripts/app-version.sh
    source "$root/Scripts/app-version.sh"
    if ! read_app_version "$root"; then
        exit 1
    fi

    if [ -z "$output" ]; then
        mkdir -p "$root/dist"
        output="$root/dist"
    fi
    if [ ! -d "$output" ] || [ -L "$output" ]; then
        echo "assemble-app.sh : le dossier de sortie n'existe pas ou est un lien : $output" >&2
        exit 1
    fi
    out_dir="$(cd "$output" && pwd -P)"
    if [ "$out_dir" = "$root/dist" ]; then
        replace_allowed=1
    fi
    app="$out_dir/$APP_NAME.app"
    if [ -L "$app" ]; then
        echo "assemble-app.sh : refus, $app est un lien symbolique." >&2
        exit 1
    fi
    if [ -e "$app" ]; then
        if [ "$replace_allowed" -ne 1 ]; then
            echo "assemble-app.sh : refus, $app existe déjà. Seul dist/ est remplacé." >&2
            exit 1
        fi
    fi
    if [ -n "$reuse_from" ] && [ ! -d "$reuse_from" ]; then
        reuse_from=""
    fi

    if ! command -v swift >/dev/null 2>&1; then
        echo "assemble-app.sh : swift est introuvable." >&2
        exit 1
    fi
    if ! command -v ditto >/dev/null 2>&1; then
        echo "assemble-app.sh : ditto est introuvable." >&2
        exit 1
    fi
    if ! check_third_party_licenses "$root"; then
        exit 1
    fi

    cd "$root"
    if ! swift build -c release --product "$APP_NAME"; then
        echo "assemble-app.sh : la compilation Release a échoué." >&2
        exit 1
    fi
    build_bin="$(swift build -c release --show-bin-path)"
    binary="$build_bin/$APP_NAME"
    config_dir="$(basename "$(dirname "$binary")" | tr '[:upper:]' '[:lower:]')"
    if [ "$config_dir" != "release" ]; then
        echo "assemble-app.sh : le binaire n'est pas celui de la configuration Release : $binary" >&2
        exit 1
    fi
    if [ ! -x "$binary" ]; then
        echo "assemble-app.sh : le binaire Release est absent." >&2
        exit 1
    fi
    if ! "$root/Scripts/build-icon.sh"; then
        echo "assemble-app.sh : l'icône n'a pas pu être construite." >&2
        exit 1
    fi
    if [ ! -f "$root/Resources/AppIcon/MediaHubCulling.icns" ]; then
        echo "assemble-app.sh : l'icône assemblée est absente." >&2
        exit 1
    fi
    reference="$(build_reference)"
    xml_reference="$(xml_text "$reference")"

    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp "$binary" "$app/Contents/MacOS/$APP_NAME"
    chmod +x "$app/Contents/MacOS/$APP_NAME"
    if ! cmp -s "$binary" "$app/Contents/MacOS/$APP_NAME"; then
        echo "assemble-app.sh : la copie assemblée n'est pas le binaire Release." >&2
        exit 1
    fi
    cp "$root/Resources/AppIcon/MediaHubCulling.icns" "$app/Contents/Resources/MediaHubCulling.icns"
    cat > "$app/Contents/Info.plist" <<PLIST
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
    <key>CFBundleShortVersionString</key><string>$APP_MARKETING_VERSION</string>
    <key>CFBundleVersion</key><string>$APP_BUILD_NUMBER</string>
    <key>CullingBuildReference</key><string>$xml_reference</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSRequiresAquaSystemAppearance</key><true/>
</dict>
</plist>
PLIST
    if ! plutil -lint "$app/Contents/Info.plist" >/dev/null; then
        echo "assemble-app.sh : Info.plist est illisible." >&2
        exit 1
    fi

    if ! CULLING_BUILD_BIN="$build_bin" "$root/Scripts/embed-localization-bundle.sh" "$app"; then
        echo "assemble-app.sh : la copie du catalogue de localisation a échoué." >&2
        exit 1
    fi

    if ! "$root/Scripts/embed-semantic-model.sh" "$app" "$reference" "$reuse_from"; then
        echo "assemble-app.sh : l'embarquement du modèle sémantique a échoué." >&2
        exit 1
    fi

    if ! copy_licenses "$root" "$app"; then
        echo "assemble-app.sh : la copie des licences a échoué." >&2
        exit 1
    fi

    echo "Version : $APP_MARKETING_VERSION ($APP_BUILD_NUMBER)"
    echo "Référence : $reference"
    echo "Assemblée (non signée) : $app"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
