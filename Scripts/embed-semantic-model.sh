#!/bin/bash
# Copie et vérifie le paquet sémantique v2 dans Resources/SemanticModelBundle/ avant codesign.
set -euo pipefail

usage() {
    echo "Usage : embed-semantic-model.sh <stage-app.app> <app-build-reference> [installed-app.app]" >&2
    echo "Variables : MEDIAHUB_SEMANTIC_MODEL_SOURCE, CULLING_SKIP_EMBED_SEMANTIC_MODEL" >&2
}

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    usage
    exit 0
fi

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
    usage
    exit 1
fi

stage_app="$1"
build_reference="$2"
installed_app="${3:-}"
root="$(cd "$(dirname "$0")/.." && pwd)"
source_default="$root/.vendor/semantic-msiglip-paquet-v2"
source="${MEDIAHUB_SEMANTIC_MODEL_SOURCE:-$source_default}"
dest="$stage_app/Contents/Resources/SemanticModelBundle"

if [ "${CULLING_SKIP_EMBED_SEMANTIC_MODEL:-}" = "1" ]; then
    echo "embed-semantic-model.sh : embarquement ignoré (CULLING_SKIP_EMBED_SEMANTIC_MODEL=1)."
    exit 0
fi

if [ ! -d "$source" ]; then
    echo "embed-semantic-model.sh : paquet source absent : $source" >&2
    echo "Préparer le paquet (voir specs/045-modele-embarque/quickstart.md § A) ou définir MEDIAHUB_SEMANTIC_MODEL_SOURCE." >&2
    exit 1
fi

config="${CULLING_CONFIGURATION:-debug}"
tool="$(swift build -c "$config" --product SemanticPackageTool --show-bin-path)/SemanticPackageTool"
if ! swift build -c "$config" --product SemanticPackageTool >/dev/null; then
    echo "embed-semantic-model.sh : échec de compilation de SemanticPackageTool." >&2
    exit 1
fi
if [ ! -x "$tool" ]; then
    echo "embed-semantic-model.sh : SemanticPackageTool introuvable." >&2
    exit 1
fi

if ! "$tool" verify "$source" >/dev/null; then
    echo "embed-semantic-model.sh : le paquet source est incomplet ou les empreintes ne correspondent pas." >&2
    exit 1
fi

source_digest="$("$tool" digest "$source")"
existing_bundle=""
if [ -n "$installed_app" ] && [ -d "$installed_app/Contents/Resources/SemanticModelBundle" ]; then
    existing_bundle="$installed_app/Contents/Resources/SemanticModelBundle"
fi
reuse_from=""
if [ -n "$existing_bundle" ] && [ -f "$existing_bundle/SemanticModelBundle.integrity.json" ]; then
    existing_digest="$(/usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["artifactManifestDigest"])' "$existing_bundle/SemanticModelBundle.integrity.json" 2>/dev/null || true)"
    if [ -n "$existing_digest" ] && [ "$existing_digest" = "$source_digest" ]; then
        reuse_from="$existing_bundle"
    fi
fi

mkdir -p "$stage_app/Contents/Resources"
rm -rf "$dest"
mkdir -p "$dest"
if [ -n "$reuse_from" ]; then
    echo "embed-semantic-model.sh : paquet inchangé (digest $source_digest), reclonage APFS depuis l'app installée."
    if cp -cR "$reuse_from/." "$dest/" 2>/dev/null; then
        :
    else
        ditto "$reuse_from" "$dest"
    fi
else
    if cp -cR "$source/." "$dest/" 2>/dev/null; then
        :
    else
        ditto "$source" "$dest"
    fi
fi
if ! "$tool" verify "$dest" >/dev/null; then
    echo "embed-semantic-model.sh : la re-vérification après copie a échoué." >&2
    exit 1
fi

if ! "$tool" write-marker "$dest" "$build_reference" >/dev/null; then
    echo "embed-semantic-model.sh : écriture du marqueur d'intégrité impossible." >&2
    exit 1
fi

echo "embed-semantic-model.sh : SemanticModelBundle prêt sous Resources/ (digest $source_digest)."