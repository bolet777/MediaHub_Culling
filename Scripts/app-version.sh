#!/bin/bash
# Lit Config/version.env : seule source de la version (slice 103).
#
#   MARKETING_VERSION=X.Y.Z  → CFBundleShortVersionString, tag vX.Y.Z
#   BUILD_NUMBER=N           → CFBundleVersion, augmenté à chaque release
#
# À sourcer. Le fichier est lu par sed, jamais exécuté.
#
#   source Scripts/app-version.sh
#   read_app_version "$root" || exit 1
#   echo "$APP_MARKETING_VERSION ($APP_BUILD_NUMBER)"

# Valeur d'une clé dans un texte au format version.env (lu sur l'entrée standard).
version_field() {
    sed -n "s/^$1=\\([^[:space:]]*\\)[[:space:]]*\$/\\1/p" | head -n 1
}

valid_marketing_version() {
    [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

valid_build_number() {
    [[ "$1" =~ ^[1-9][0-9]*$ ]]
}

# 0 si la version $1 est strictement supérieure à $2 (X.Y.Z, ordre numérique).
version_greater() {
    [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]
}

# Remplit APP_MARKETING_VERSION et APP_BUILD_NUMBER. 1 si le fichier manque ou
# si une valeur est mal formée.
read_app_version() {
    local root="$1"
    local file="$root/Config/version.env"
    if [ ! -f "$file" ]; then
        echo "app-version.sh : fichier de version absent : $file" >&2
        return 1
    fi
    APP_MARKETING_VERSION="$(version_field MARKETING_VERSION < "$file")"
    APP_BUILD_NUMBER="$(version_field BUILD_NUMBER < "$file")"
    if ! valid_marketing_version "$APP_MARKETING_VERSION"; then
        echo "app-version.sh : MARKETING_VERSION doit être X.Y.Z dans $file (lu : ${APP_MARKETING_VERSION:-<vide>})." >&2
        return 1
    fi
    if ! valid_build_number "$APP_BUILD_NUMBER"; then
        echo "app-version.sh : BUILD_NUMBER doit être un entier positif dans $file (lu : ${APP_BUILD_NUMBER:-<vide>})." >&2
        return 1
    fi
}
