#!/bin/bash
# Chemins et outils partagés par les scripts de publication (slice 103).
# À sourcer, pas à exécuter.
#
# Aucun identifiant n'est affiché : ni Apple ID, ni équipe, ni empreinte de
# certificat. Le profil notarytool reste dans le trousseau.

_RELEASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd "$_RELEASE_DIR/../.." && pwd -P)"
DIST="$ROOT/dist"
APP_NAME="MediaHubCulling"
APP="$DIST/$APP_NAME.app"
ENTITLEMENTS="$ROOT/Config/MediaHubCulling.entitlements"
NOTARY_PROFILE="${MEDIAHUB_NOTARY_PROFILE:-mediahub-notary}"
REPO_SLUG="bolet777/MediaHub_Culling"
ARCH="arm64"
STABLE_NAME="$APP_NAME-macos-$ARCH.dmg"
APP_MARKER="$DIST/.app-notarized"
# Limite d'un asset de GitHub Release.
GITHUB_ASSET_LIMIT=2147483648

# shellcheck source=Scripts/app-version.sh
source "$ROOT/Scripts/app-version.sh"

require_arm64_macos() {
    if [ "$(uname -s)" != "Darwin" ] || [ "$(uname -m)" != "$ARCH" ]; then
        echo "La publication se fait sur un Mac Apple Silicon (arm64)." >&2
        exit 1
    fi
}

# VERSION, BUILD, TAG, RELEASE_NAME, DMG, NOTES.
load_version() {
    if ! read_app_version "$ROOT"; then
        exit 1
    fi
    VERSION="$APP_MARKETING_VERSION"
    BUILD="$APP_BUILD_NUMBER"
    TAG="v$VERSION"
    RELEASE_NAME="$APP_NAME-$VERSION-macos-$ARCH"
    DMG="$DIST/$RELEASE_NAME.dmg"
    NOTES="$DIST/$RELEASE_NAME-notes.md"
}

# Empreinte du premier certificat « Developer ID Application ». À passer à
# codesign, jamais à afficher.
developer_id_hash() {
    security find-identity -v -p codesigning 2>/dev/null \
        | awk '/"Developer ID Application: /{ print $2; exit }'
}

notary_profile_ready() {
    xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1
}

print_signing_setup() {
    cat >&2 <<EOF
Prérequis de publication (une seule fois) :

1. Certificat « Developer ID Application » dans le trousseau
   (Xcode → Réglages → Comptes → équipe → Gérer les certificats → + →
   Developer ID Application). Un certificat Apple Development ne suffit pas.

2. Profil de notarisation, enregistré dans le trousseau. Créer un mot de passe
   pour app sur https://appleid.apple.com, puis lancer :

   xcrun notarytool store-credentials ${NOTARY_PROFILE} --apple-id <votre Apple ID> --team-id <ID d'équipe>

   L'outil demande le mot de passe pour app. L'ID d'équipe est le code de
   10 caractères entre parenthèses dans le nom du certificat.
   Autre nom de profil : MEDIAHUB_NOTARY_PROFILE=<nom>.

3. gh connecté : gh auth login
EOF
}

# Demande « oui » au terminal. 1 sinon, ou sans terminal.
confirm() {
    local prompt="$1"
    local answer=""
    if [ ! -t 0 ]; then
        echo "Pas de terminal pour confirmer : arrêt. ($prompt)" >&2
        return 1
    fi
    printf '%s\nTaper « oui » pour continuer : ' "$prompt"
    read -r answer || return 1
    [ "$answer" = "oui" ]
}

# Soumet un fichier à la notarisation Apple et attend la réponse.
# Le journal d'un refus est écrit dans dist/, pas affiché.
notarize_file() {
    local file="$1"
    local label="$2"
    local result id status log
    echo "Notarisation Apple de $(basename "$file") : envoi puis attente (plusieurs minutes)..."
    if ! result="$(xcrun notarytool submit "$file" --keychain-profile "$NOTARY_PROFILE" \
        --wait --output-format json 2>"$DIST/notary-$label.err")"; then
        echo "La soumission à la notarisation a échoué. Détail : $DIST/notary-$label.err" >&2
        return 1
    fi
    id="$(printf '%s' "$result" | /usr/bin/python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("id",""))' 2>/dev/null || true)"
    status="$(printf '%s' "$result" | /usr/bin/python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("status",""))' 2>/dev/null || true)"
    echo "Notarisation : ${status:-inconnue}"
    if [ "$status" != "Accepted" ]; then
        log="$DIST/notary-$label-log.json"
        if [ -n "$id" ]; then
            xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" "$log" >/dev/null 2>&1 || true
        fi
        echo "Refusée par Apple. Journal : $log" >&2
        return 1
    fi
    rm -f "$DIST/notary-$label.err"
}

# Verdict Gatekeeper sans la ligne « origin= » (nom et équipe du certificat).
gatekeeper_summary() {
    spctl "$@" 2>&1 | grep -v '^origin=' || true
}

# Taille lisible en Mo, base 1000 comme le Finder.
size_mb() {
    local bytes
    bytes=$(stat -f %z "$1")
    /usr/bin/python3 -I -c 'import sys; print(f"{int(sys.argv[1]) / 1e6:.0f} Mo ({int(sys.argv[1])} octets)")' "$bytes"
}
