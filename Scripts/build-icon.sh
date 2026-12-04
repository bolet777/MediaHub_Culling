#!/bin/bash
# Construit Resources/AppIcon/MediaHubCulling.icns.
#
# Dessin, laissé intact :
#   Resources/AppIcon/MediaHubCulling-diaphragme.png
#   copie octet pour octet de
#   ~/Documents/ChatGPT/Photo Culling/output/icons/MediaHub_Culling-diaphragme-1024.png
#
# Le fond clair vu précédemment ne venait pas de ce dessin. L'icône gardait
# ses pixels transparents, et macOS les remplaçait par sa plaque grise.
# Ce script ajoute à part un fond bronze opaque, carré, plein cadre : aucun
# masque arrondi et aucune bordure, pour ne pas doubler le masque du système.
# L'ouverture du diaphragme laisse voir ce fond. Les pixels opaques du dessin
# ne sont pas modifiés.
#
#   ./Scripts/build-icon.sh
#
# ./Scripts/run-app.sh appelle ce script avant d'assembler le bundle.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
drawing="$root/Resources/AppIcon/MediaHubCulling-diaphragme.png"
reference="$HOME/Documents/ChatGPT/Photo Culling/output/icons/MediaHub_Culling-diaphragme-1024.png"
dest="$root/Resources/AppIcon/MediaHubCulling.icns"

if [ ! -f "$drawing" ]; then
    echo "build-icon.sh : dessin absent : $drawing" >&2
    exit 1
fi
if [ ! -f "$reference" ]; then
    echo "build-icon.sh : source absente : $reference" >&2
    exit 1
fi
if ! cmp -s "$drawing" "$reference"; then
    echo "build-icon.sh : la copie du dépôt diffère de la source transparente." >&2
    echo "Recopier sans réencoder :" >&2
    echo "  cp \"$reference\" \"$drawing\"" >&2
    exit 1
fi

sips_value() {
    local key="$1"
    local file="$2"
    sips -g "$key" "$file" | awk -v key="$key" '$1 == key":" { print $2; exit }'
}

width="$(sips_value pixelWidth "$drawing")"
height="$(sips_value pixelHeight "$drawing")"
alpha="$(sips_value hasAlpha "$drawing")"
if [ "$width" != "1024" ] || [ "$height" != "1024" ] || [ "$alpha" != "yes" ]; then
    echo "build-icon.sh : le dessin doit être un PNG 1024 × 1024 avec transparence (lu ${width}×${height}, alpha ${alpha})." >&2
    exit 1
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/culling-icon.XXXXXX")"
trap 'rm -rf "$work"' EXIT
master="$work/master.png"

python3 - "$drawing" "$master" <<'PY'
import sys
import numpy as np
from PIL import Image

drawing_path, master_path = sys.argv[1], sys.argv[2]
source = np.array(Image.open(drawing_path).convert("RGBA"))
if source.shape != (1024, 1024, 4):
    raise SystemExit("build-icon.sh : le dessin n'est pas un RGBA 1024 × 1024.")

rgb = source[..., :3].astype(np.float32)
alpha = source[..., 3:4].astype(np.float32) / 255.0
yy, xx = np.mgrid[0:1024, 0:1024].astype(np.float32)
nx = xx / 1023.0
ny = yy / 1023.0
dist = np.sqrt(nx * nx + (ny * 0.92) ** 2)
dist = np.clip(dist / 1.35, 0, 1)
smooth = dist * dist * (3 - 2 * dist)
light = np.array([70, 47, 34], np.float32)
dark = np.array([38, 26, 22], np.float32)
background = dark + (light - dark) * (1.0 - smooth)[..., None]
composed = np.clip(np.rint(rgb * alpha + background * (1.0 - alpha)), 0, 255).astype(np.uint8)

opaque = source[..., 3] == 255
if not np.array_equal(composed[opaque], source[..., :3][opaque]):
    raise SystemExit("build-icon.sh : des pixels opaques du diaphragme ont changé.")
partial_white = (composed.min(axis=2) > 210) & (source[..., 3] < 200)
if int(partial_white.sum()) != 0:
    raise SystemExit("build-icon.sh : un halo clair est apparu autour du dessin.")
if composed[512, 512].max() > 90 or composed[0, 0].max() > 90 or composed[-1, -1].max() > 90:
    raise SystemExit("build-icon.sh : le fond n'est pas le bronze sombre attendu.")
if composed[512, 512].min() < 16:
    raise SystemExit("build-icon.sh : l'ouverture ne laisse pas voir le fond bronze.")

Image.fromarray(composed, "RGB").save(master_path, format="PNG", compress_level=9)
PY

iconset="$work/MediaHubCulling.iconset"
mkdir -p "$iconset"

write_size() {
    local pixels="$1"
    local name="$2"
    local out="$iconset/$name"
    if [ "$pixels" = "1024" ]; then
        cp "$master" "$out"
    else
        sips -z "$pixels" "$pixels" "$master" --out "$out" >/dev/null
    fi
    local got_w got_h
    got_w="$(sips_value pixelWidth "$out")"
    got_h="$(sips_value pixelHeight "$out")"
    if [ "$got_w" != "$pixels" ] || [ "$got_h" != "$pixels" ]; then
        echo "build-icon.sh : $name n'est pas un PNG ${pixels}×${pixels}." >&2
        exit 1
    fi
}

write_size 16 icon_16x16.png
write_size 32 icon_16x16@2x.png
cp "$iconset/icon_16x16@2x.png" "$iconset/icon_32x32.png"
write_size 64 icon_32x32@2x.png
write_size 128 icon_128x128.png
write_size 256 icon_128x128@2x.png
cp "$iconset/icon_128x128@2x.png" "$iconset/icon_256x256.png"
write_size 512 icon_256x256@2x.png
cp "$iconset/icon_256x256@2x.png" "$iconset/icon_512x512.png"
write_size 1024 icon_512x512@2x.png

iconutil -c icns "$iconset" -o "$work/MediaHubCulling.icns"

check="$work/check.iconset"
iconutil -c iconset -o "$check" "$work/MediaHubCulling.icns"
python3 - "$master" "$check" <<'PY'
import sys
import numpy as np
from PIL import Image

master = np.array(Image.open(sys.argv[1]).convert("RGB"))
folder = sys.argv[2]
big = np.array(Image.open(f"{folder}/icon_512x512@2x.png").convert("RGB"))
if not np.array_equal(master, big):
    raise SystemExit("build-icon.sh : la représentation 1024 de l'icns diffère du fond composé.")
for name in (
    "icon_16x16.png",
    "icon_32x32.png",
    "icon_32x32@2x.png",
    "icon_128x128.png",
    "icon_256x256.png",
    "icon_512x512.png",
    "icon_512x512@2x.png",
):
    image = np.array(Image.open(f"{folder}/{name}").convert("RGB"))
    if image[0, 0].max() > 120 or image[-1, -1].max() > 120 or image[image.shape[0] // 2, image.shape[1] // 2].max() > 140:
        raise SystemExit(f"build-icon.sh : {name} n'a pas le fond bronze sombre.")
PY

mkdir -p "$(dirname "$dest")"
if [ -f "$dest" ] && cmp -s "$work/MediaHubCulling.icns" "$dest"; then
    echo "Icône inchangée : $dest"
else
    cp "$work/MediaHubCulling.icns" "$dest"
    echo "Icône écrite : $dest"
fi
