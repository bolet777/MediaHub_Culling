#!/bin/bash
# Signe dist/MediaHubCulling.app avec le certificat Developer ID, puis le
# notarise et l'agrafe. Appelé par ./publish.sh.
#
#   Scripts/release/notarize-app.sh             signe, notarise, agrafe
#   Scripts/release/notarize-app.sh --sign-only signe seulement (--dry-run)
#
# Le bundle ne doit contenir qu'un Mach-O : le binaire principal. Le modèle
# (.mlmodelc) et le catalogue de localisation sont des ressources scellées par
# la signature du bundle.
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"
require_arm64_macos

sign_only=0
case "${1:-}" in
    "") ;;
    --sign-only) sign_only=1 ;;
    *)
        echo "notarize-app.sh : argument inconnu : $1" >&2
        exit 1
        ;;
esac

load_version
rm -f "$APP_MARKER"

if [ ! -d "$APP" ] || [ -L "$APP" ]; then
    echo "notarize-app.sh : $APP est absent. Lancer ./Scripts/assemble-app.sh." >&2
    exit 1
fi
identity="$(developer_id_hash)"
if [ -z "$identity" ]; then
    echo "notarize-app.sh : aucun certificat Developer ID Application dans le trousseau." >&2
    print_signing_setup
    exit 1
fi
if [ "$sign_only" -eq 0 ] && ! notary_profile_ready; then
    echo "notarize-app.sh : profil de notarisation « $NOTARY_PROFILE » absent ou invalide." >&2
    print_signing_setup
    exit 1
fi
if grep -q 'get-task-allow' "$ENTITLEMENTS"; then
    echo "notarize-app.sh : refus, get-task-allow est dans les entitlements." >&2
    exit 1
fi

# Un seul Mach-O attendu.
main_binary="$APP/Contents/MacOS/$APP_NAME"
others="$(find "$APP" -type f -print0 \
    | LC_ALL=C xargs -0 file -N -F $'\t' 2>/dev/null \
    | LC_ALL=C awk -F '\t' '$2 ~ /Mach-O/ { print $1 }' \
    | grep -v -x -F "$main_binary" || true)"
if [ -n "$others" ]; then
    echo "notarize-app.sh : refus, Mach-O inattendus (à signer séparément) :" >&2
    printf '%s\n' "$others" >&2
    exit 1
fi
if ! file -b "$main_binary" | grep -q 'arm64'; then
    echo "notarize-app.sh : le binaire n'est pas arm64." >&2
    exit 1
fi

echo "Signature Developer ID (runtime renforcé, horodatage)..."
codesign --force --options runtime --timestamp \
    --entitlements "$ENTITLEMENTS" --sign "$identity" "$APP"
codesign --verify --deep --strict "$APP"
flags="$(codesign -dv "$APP" 2>&1 | sed -n 's/^CodeDirectory .*flags=[^(]*(\([^)]*\)).*/\1/p')"
case ",$flags," in
    *,runtime,*) ;;
    *)
        echo "notarize-app.sh : le runtime renforcé n'est pas dans la signature ($flags)." >&2
        exit 1
        ;;
esac
if ! codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q 'com.apple.security.app-sandbox'; then
    echo "notarize-app.sh : les entitlements de sandbox manquent dans la signature." >&2
    exit 1
fi
echo "Signée : $APP"

if [ "$sign_only" -eq 1 ]; then
    echo "Notarisation de l'app sautée (--dry-run)."
    exit 0
fi

upload="$DIST/$APP_NAME-notarize.zip"
rm -f "$upload"
ditto -c -k --keepParent "$APP" "$upload"
if ! notarize_file "$upload" app; then
    rm -f "$upload"
    exit 1
fi
rm -f "$upload"
xcrun stapler staple "$APP" >/dev/null
xcrun stapler validate "$APP" >/dev/null
gatekeeper_summary -a -t exec -vv "$APP"
printf '%s %s %s\n' "$VERSION" "$BUILD" "$(git -C "$ROOT" rev-parse HEAD)" > "$APP_MARKER"
echo "App notarisée et agrafée : $APP"
