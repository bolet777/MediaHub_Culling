#!/bin/bash
# Publie une version : DMG notarisé et GitHub Release. Voir Scripts/release/publish.sh.
exec "$(cd "$(dirname "$0")" && pwd -P)/Scripts/release/publish.sh" "$@"
