#!/bin/bash
# Construit dist/MediaHubCulling-<version>-macos-arm64.dmg : l'app et un lien
# vers /Applications. Signe l'image, puis la notarise et l'agrafe.
# Appelé par ./publish.sh. C'est le fichier téléchargé.
#
#   Scripts/release/package-dmg.sh               app notarisée exigée
#   Scripts/release/package-dmg.sh --no-notarize image signée seulement (--dry-run)
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"
require_arm64_macos

notarize=1
case "${1:-}" in
    "") ;;
    --no-notarize) notarize=0 ;;
    *)
        echo "package-dmg.sh : argument inconnu : $1" >&2
        exit 1
        ;;
esac

load_version
WORK="$DIST/dmg-staging"
STAGE="$WORK/$APP_NAME"
VOLUME="MediaHub Culling"

if [ ! -d "$APP" ] || [ -L "$APP" ]; then
    echo "package-dmg.sh : $APP est absent." >&2
    exit 1
fi
if [ "$notarize" -eq 1 ]; then
    if [ ! -f "$APP_MARKER" ] || [ "$(cut -d' ' -f1-2 "$APP_MARKER")" != "$VERSION $BUILD" ]; then
        echo "package-dmg.sh : l'app de cette version n'est pas notarisée. ./publish.sh le fait avant l'image." >&2
        exit 1
    fi
    if ! xcrun stapler validate "$APP" >/dev/null 2>&1; then
        echo "package-dmg.sh : le ticket de notarisation n'est pas agrafé à l'app." >&2
        exit 1
    fi
fi
identity="$(developer_id_hash)"
if [ -z "$identity" ]; then
    echo "package-dmg.sh : aucun certificat Developer ID Application dans le trousseau." >&2
    exit 1
fi

# Image construite depuis un dossier de préparation, sans montage : l'app
# (clone APFS quand c'est possible) et un lien vers /Applications.
rm -rf "$WORK"
mkdir -p "$STAGE"
trap 'rm -rf "$WORK"' EXIT
if ! cp -cR "$APP" "$STAGE/" 2>/dev/null; then
    ditto "$APP" "$STAGE/$APP_NAME.app"
fi
ln -s /Applications "$STAGE/Applications"
if ! codesign --verify --strict "$STAGE/$APP_NAME.app"; then
    echo "package-dmg.sh : la copie de l'app dans l'image ne se vérifie pas." >&2
    exit 1
fi
echo "Image disque : app de $(du -sm "$APP" | awk '{ print $1 }') Mo, compression..."
rm -f "$DMG"
hdiutil create -volname "$VOLUME" -srcfolder "$STAGE" -fs HFS+ \
    -format UDZO -imagekey zlib-level=9 -ov "$DMG" >/dev/null
rm -rf "$WORK"
trap - EXIT

bytes="$(stat -f %z "$DMG")"
if [ "$bytes" -ge "$GITHUB_ASSET_LIMIT" ]; then
    echo "package-dmg.sh : l'image dépasse la limite des assets GitHub (2 Gio) : $(size_mb "$DMG")." >&2
    exit 1
fi

codesign --force --timestamp --sign "$identity" "$DMG"
codesign --verify --strict "$DMG"
echo "Image signée : $DMG"

cat > "$NOTES" <<EOF
MediaHub Culling ${VERSION} (build ${BUILD})

macOS 14 ou plus récent, Mac Apple Silicon.

1. Télécharger l'image disque.
2. L'ouvrir.
3. Glisser MediaHubCulling dans Applications.
4. Ouvrir MediaHubCulling depuis Applications.

Signée et notarisée par Apple. Le modèle de recherche par contenu (mSigLIP,
Apache 2.0, converti en Core ML FP16) est inclus : aucun téléchargement.
Licences : MediaHubCulling.app/Contents/Resources/Licenses/.

---

macOS 14 or later, Apple silicon Mac. Open the disk image and drag
MediaHubCulling to Applications. Signed and notarized. The content search model
(mSigLIP, Apache 2.0, converted to Core ML FP16) is included.

Source (MIT): https://github.com/${REPO_SLUG}
EOF

if [ "$notarize" -eq 0 ]; then
    echo "Notarisation de l'image sautée (--dry-run)."
    exit 0
fi

notarize_file "$DMG" dmg
xcrun stapler staple "$DMG" >/dev/null
xcrun stapler validate "$DMG" >/dev/null
gatekeeper_summary -a -t open --context context:primary-signature -vv "$DMG"
echo "Image notarisée et agrafée : $DMG"
