#!/bin/bash
# Publie dist/MediaHubCulling-<version>-macos-arm64.dmg sur une GitHub Release
# vX.Y.Z, avec sa copie au nom stable MediaHubCulling-macos-arm64.dmg pour le
# lien releases/latest/download du README. Appelé par ./publish.sh après le
# push ; peut être relancé seul si gh a échoué. Le DMG n'est jamais commité.
# Une release existante n'est jamais remplacée.
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"
require_arm64_macos
load_version
cd "$ROOT"

STABLE="$DIST/$STABLE_NAME"

if [ ! -f "$DMG" ]; then
    echo "publish-release.sh : $DMG est absent. Lancer ./publish.sh." >&2
    exit 1
fi
if [ ! -f "$NOTES" ]; then
    echo "publish-release.sh : $NOTES est absent. Lancer ./publish.sh." >&2
    exit 1
fi
if ! xcrun stapler validate "$DMG" >/dev/null 2>&1; then
    echo "publish-release.sh : refus, l'image n'est pas notarisée et agrafée." >&2
    exit 1
fi
if ! gh auth status >/dev/null 2>&1; then
    echo "publish-release.sh : gh n'est pas connecté. Lancer : gh auth login" >&2
    exit 1
fi
if gh release view "$TAG" --repo "$REPO_SLUG" >/dev/null 2>&1; then
    echo "publish-release.sh : refus, la release $TAG existe déjà. Rien n'est remplacé." >&2
    exit 1
fi
head_commit="$(git rev-parse HEAD)"
remote_main="$(git ls-remote origin refs/heads/main | awk '{ print $1 }')"
if [ "$remote_main" != "$head_commit" ]; then
    echo "publish-release.sh : refus, origin/main ne pointe pas sur le commit local. Pousser main d'abord." >&2
    exit 1
fi

cp -f "$DMG" "$STABLE"

echo "Release $TAG sur $REPO_SLUG, commit $(git rev-parse --short HEAD)"
echo "  $(basename "$DMG") — $(size_mb "$DMG")"
echo "  $STABLE_NAME (copie au nom stable)"
if ! confirm "Créer la release publique $TAG avec ces deux fichiers ?"; then
    echo "Release non créée. Relancer : ./Scripts/release/publish-release.sh"
    exit 1
fi

gh release create "$TAG" "$DMG" "$STABLE" \
    --repo "$REPO_SLUG" \
    --target "$head_commit" \
    --title "MediaHub Culling $VERSION" \
    --notes-file "$NOTES" \
    --latest
git fetch --quiet origin "refs/tags/$TAG:refs/tags/$TAG" || true
echo "Release : https://github.com/$REPO_SLUG/releases/tag/$TAG"
echo "Lien stable : https://github.com/$REPO_SLUG/releases/latest/download/$STABLE_NAME"
