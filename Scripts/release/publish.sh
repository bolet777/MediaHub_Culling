#!/bin/bash
# Publie une version de MediaHubCulling (slice 103). Point d'entrée : ./publish.sh
#
#   ./publish.sh
#       gardes, ./Scripts/test.sh full, assemblage Release, signature
#       Developer ID, notarisation et agrafe de l'app, DMG signé, notarisé et
#       agrafé, puis confirmation avant git push et avant gh release create.
#   ./publish.sh --dry-run [--skip-tests]
#       gardes, tests (sauf --skip-tests), assemblage, signature et DMG signé
#       dans dist/. Ni notarisation, ni push, ni release. Les gardes d'état Git
#       et l'absence de gh ou du profil notarytool y sont des avertissements.
#
# Version : Config/version.env (MARKETING_VERSION, BUILD_NUMBER), tag vX.Y.Z.
# Aucun identifiant n'est affiché. Le DMG reste dans dist/, ignoré par Git.
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/common.sh"

usage() {
    printf '%s\n' "Usage : ./publish.sh [--dry-run [--skip-tests]]"
}

dry_run=0
skip_tests=0
for arg in "$@"; do
    case "$arg" in
        --dry-run) dry_run=1 ;;
        --skip-tests) skip_tests=1 ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            echo "publish.sh : argument inconnu : $arg" >&2
            usage >&2
            exit 1
            ;;
    esac
done
if [ "$skip_tests" -eq 1 ] && [ "$dry_run" -eq 0 ]; then
    echo "publish.sh : refus, --skip-tests n'est accepté qu'avec --dry-run." >&2
    exit 1
fi

require_arm64_macos
cd "$ROOT"
load_version

errors=0
warnings=0
# Toujours bloquant.
refuse() {
    echo "  REFUS : $1" >&2
    errors=$((errors + 1))
}
# Bloquant en publication, avertissement en --dry-run.
refuse_unless_dry() {
    if [ "$dry_run" -eq 1 ]; then
        echo "  AVERTISSEMENT (refusé hors --dry-run) : $1"
        warnings=$((warnings + 1))
    else
        refuse "$1"
    fi
}

if [ "$dry_run" -eq 1 ]; then
    echo "== MediaHubCulling $VERSION (build $BUILD) : essai à blanc =="
else
    echo "== MediaHubCulling $VERSION (build $BUILD) : publication =="
fi
echo "Gardes :"

branch="$(git branch --show-current)"
if [ "$branch" != "main" ]; then
    refuse_unless_dry "branche « ${branch:-détachée} », main attendue."
fi
if [ -n "$(git status --porcelain)" ]; then
    refuse_unless_dry "le dossier n'est pas propre (git status). Le tag doit correspondre à l'image."
fi
if git fetch --quiet origin main 2>/dev/null; then
    if ! git merge-base --is-ancestor origin/main HEAD; then
        refuse_unless_dry "origin/main contient des commits absents de HEAD."
    fi
else
    refuse_unless_dry "origin injoignable (git fetch)."
fi

if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    refuse "le tag $TAG existe déjà en local. Augmenter MARKETING_VERSION dans Config/version.env."
fi
if [ -n "$(git ls-remote --tags origin "refs/tags/$TAG" 2>/dev/null)" ]; then
    refuse "le tag $TAG existe déjà sur origin."
fi
last_tag="$(git tag -l 'v[0-9]*' --sort=-v:refname | head -n 1)"
if [ -n "$last_tag" ]; then
    last_version="${last_tag#v}"
    last_build="$(git show "$last_tag:Config/version.env" 2>/dev/null | version_field BUILD_NUMBER || true)"
    if ! valid_build_number "${last_build:-}"; then last_build=0; fi
    if ! version_greater "$VERSION" "$last_version"; then
        refuse "MARKETING_VERSION $VERSION n'est pas supérieure à $last_version ($last_tag)."
    fi
    if [ "$BUILD" -le "$last_build" ]; then
        refuse "BUILD_NUMBER $BUILD n'est pas supérieur à $last_build ($last_tag)."
    fi
    echo "  Version précédente : $last_tag (build $last_build)"
else
    echo "  Première release : aucun tag v* existant."
fi

if ! command -v gh >/dev/null 2>&1; then
    refuse_unless_dry "gh est introuvable (brew install gh, puis gh auth login)."
elif ! gh auth status >/dev/null 2>&1; then
    refuse_unless_dry "gh n'est pas connecté (gh auth login)."
fi
if [ -z "$(developer_id_hash)" ]; then
    refuse "aucun certificat Developer ID Application dans le trousseau."
fi
if ! notary_profile_ready; then
    refuse_unless_dry "profil de notarisation « $NOTARY_PROFILE » absent (xcrun notarytool store-credentials, voir README)."
fi
model_source="${MEDIAHUB_SEMANTIC_MODEL_SOURCE:-$ROOT/.vendor/semantic-msiglip-paquet-v2}"
if [ ! -d "$model_source" ]; then
    refuse "paquet sémantique absent : $model_source (specs/045-modele-embarque/quickstart.md)."
fi
if [ -n "${CULLING_SKIP_EMBED_SEMANTIC_MODEL:-}" ]; then
    echo "  CULLING_SKIP_EMBED_SEMANTIC_MODEL est ignorée : la release embarque le modèle."
    unset CULLING_SKIP_EMBED_SEMANTIC_MODEL
fi

if [ "$errors" -gt 0 ]; then
    echo "publish.sh : $errors garde(s) refusée(s). Rien n'a été construit ni publié." >&2
    if ! notary_profile_ready || [ -z "$(developer_id_hash)" ]; then
        print_signing_setup
    fi
    exit 1
fi
echo "  Gardes passées ($warnings avertissement(s))."

if [ "$skip_tests" -eq 1 ]; then
    echo "Tests : sautés (--skip-tests, accepté en --dry-run seulement)."
else
    echo "Tests : ./Scripts/test.sh full"
    if ! "$ROOT/Scripts/test.sh" full; then
        echo "publish.sh : les tests ont échoué. Rien n'a été construit ni publié." >&2
        exit 1
    fi
fi

echo "Assemblage Release..."
"$ROOT/Scripts/assemble-app.sh"
plist="$APP/Contents/Info.plist"
if [ "$(plutil -extract CFBundleShortVersionString raw -o - "$plist")" != "$VERSION" ] \
    || [ "$(plutil -extract CFBundleVersion raw -o - "$plist")" != "$BUILD" ]; then
    echo "publish.sh : la version de l'Info.plist ne correspond pas à Config/version.env." >&2
    exit 1
fi
for required in \
    "Contents/Resources/SemanticModelBundle/SemanticModelBundle.integrity.json" \
    "Contents/Resources/Licenses/NOTICE.txt" \
    "Contents/Resources/Licenses/Apache-2.0.txt" \
    "Contents/Resources/Licenses/MediaHubCulling-LICENSE.txt"; do
    if [ ! -f "$APP/$required" ]; then
        echo "publish.sh : élément absent du bundle : $required" >&2
        exit 1
    fi
done

if [ "$dry_run" -eq 1 ]; then
    "$_RELEASE_DIR/notarize-app.sh" --sign-only
    "$_RELEASE_DIR/package-dmg.sh" --no-notarize
    echo
    echo "== Essai à blanc terminé =="
    echo "App : $APP ($(du -sh "$APP" | awk '{ print $1 }'))"
    echo "Image : $DMG"
    echo "Taille de l'image : $(size_mb "$DMG")"
    echo "Notes : $NOTES"
    echo "Non notarisée : ne pas distribuer. Rien n'a été poussé ni publié."
    if [ "$warnings" -gt 0 ]; then
        echo "$warnings avertissement(s) ci-dessus : refusés par ./publish.sh."
    fi
    exit 0
fi

"$_RELEASE_DIR/notarize-app.sh"
"$_RELEASE_DIR/package-dmg.sh"

if [ -n "$(git status --porcelain)" ]; then
    echo "publish.sh : le build a modifié des fichiers suivis (git status). Rien n'a été poussé ni publié." >&2
    git status --short >&2
    exit 1
fi

echo "Image prête : $DMG — $(size_mb "$DMG")"
if ! confirm "Pousser main ($(git rev-parse --short HEAD)) vers origin ?"; then
    echo "Rien n'a été poussé ni publié. L'image reste dans dist/."
    exit 1
fi
git push origin main

"$_RELEASE_DIR/publish-release.sh"
