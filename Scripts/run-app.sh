#!/bin/bash
# Construit MediaHubCulling, l'assemble en .app sandboxée dans .build/, puis la
# lance. Rien n'est installé dans /Applications.
#
#   Scripts/run-app.sh            construit et lance
#   Scripts/run-app.sh --build    construit seulement
#
# Signature : une identité "Apple Development" du trousseau est utilisée si elle
# existe (les signets de dossier survivent alors aux reconstructions). Sinon
# signature ad hoc : les signets survivent aux relancements, pas aux
# reconstructions. CULLING_SIGN_IDENTITY force une identité.
#
# Environnement d'essai séparé : CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test
# construit une application distincte (.build/app-test/) avec son propre
# conteneur sandbox, donc son propre catalogue et son propre cache. Le conteneur
# de l'application normale n'est ni lu ni écrit.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${CULLING_CONFIGURATION:-debug}"
APP_NAME="MediaHubCulling"
BUNDLE_ID="${CULLING_BUNDLE_ID:-com.mediahub.MediaHubCulling}"
if [ "$BUNDLE_ID" = "com.mediahub.MediaHubCulling" ]; then
    APP_DIR="$ROOT/.build/app/$APP_NAME.app"
else
    APP_DIR="$ROOT/.build/app-test/$APP_NAME.app"
fi

swift build -c "$CONFIG" --product "$APP_NAME"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSRequiresAquaSystemAppearance</key><true/>
</dict>
</plist>
PLIST

IDENTITY="${CULLING_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
    IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
        | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1)"
fi
if [ -z "$IDENTITY" ]; then IDENTITY="-"; fi
echo "Signature : ${IDENTITY/#-/ad hoc}"

codesign --force --sign "$IDENTITY" \
    --entitlements "$ROOT/Config/MediaHubCulling.entitlements" \
    --options runtime "$APP_DIR"
codesign --verify --strict "$APP_DIR"

echo "Application : $APP_DIR"
if [ "${1:-}" != "--build" ]; then
    open "$APP_DIR"
fi
