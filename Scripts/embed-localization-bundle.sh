#!/bin/bash
# Copie le bundle de ressources SwiftPM (catalogue Localizable) dans le .app avant codesign.
set -euo pipefail

usage() {
    echo "Usage : embed-localization-bundle.sh <stage-app.app>" >&2
    echo "Variable requise : CULLING_BUILD_BIN (dossier Products de la même configuration que le binaire copié)." >&2
}

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    usage
    exit 0
fi

if [ "$#" -ne 1 ]; then
    usage
    exit 1
fi

stage_app="$1"

if [ -z "${CULLING_BUILD_BIN:-}" ]; then
    echo "embed-localization-bundle.sh : CULLING_BUILD_BIN est requis (dossier de build du binaire assemblé)." >&2
    exit 1
fi

bin_dir="$CULLING_BUILD_BIN"
bundle="$bin_dir/MediaHubCulling_MediaHubCulling.bundle"

if [ ! -d "$bundle" ]; then
    echo "embed-localization-bundle.sh : bundle de localisation absent : $bundle" >&2
    exit 1
fi

dest="$stage_app/Contents/Resources/MediaHubCulling_MediaHubCulling.bundle"
mkdir -p "$stage_app/Contents/Resources"
rm -rf "$dest"
if cp -cR "$bundle" "$dest" 2>/dev/null; then
    :
else
    ditto "$bundle" "$dest"
fi

script_dir=$(cd "$(dirname "$0")" && pwd)
info_src="$script_dir/../Resources/AppInfoPlistStrings"
for lang in fr en; do
    src="$info_src/${lang}.lproj"
    if [ ! -d "$src" ]; then
        echo "embed-localization-bundle.sh : InfoPlist.strings absent : $src" >&2
        exit 1
    fi
    info_dest="$stage_app/Contents/Resources/${lang}.lproj"
    rm -rf "$info_dest"
    mkdir -p "$info_dest"
    cp "$src/InfoPlist.strings" "$info_dest/InfoPlist.strings"
done