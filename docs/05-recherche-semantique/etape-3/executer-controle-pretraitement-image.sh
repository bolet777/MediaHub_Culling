#!/usr/bin/env bash
# Prétraitement image Swift — contrôles isolés (pas d’install app, pas d’index).
set -euo pipefail

ETAPE1="/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1"
ETAPE2="/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2"
ETAPE3="/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3"
DOCS="/Volumes/Photos/_DevTools/MediaHub_Culling/docs/05-recherche-semantique/etape-3"
PKG="$ETAPE3/pretraitement-image-msiglip"
BIN="$PKG/.build/release/ControlePretraitementImage"
DONNEES="$ETAPE3/donnees-image"
RESULTATS="$ETAPE3/resultats-image"
MODELE="$ETAPE2/controle-image/image-fp16.mlpackage"

mkdir -p "$RESULTATS"

if [[ ! -f "$DONNEES/manifeste.json" ]]; then
  echo "Préparation références Python…"
  "$ETAPE1/venv/bin/python" "$DOCS/preparer-references-image-swift.py"
fi

echo "Compilation Swift (release)…"
(cd "$PKG" && swift build -c release)

for mode in phrase lot32 fixtures; do
  echo "Contrôle $mode…"
  "$BIN" --mode "$mode" --donnees "$DONNEES" --modele "$MODELE" \
    --sortie "$RESULTATS/controle-$mode.json"
done

LOT32_SOUS="$(python3 - <<PY
import json
j=json.load(open("$RESULTATS/controle-lot32.json"))
print(j.get("lot32_sous_seuil_0_99", 999))
PY
)"

if [[ "$LOT32_SOUS" != "0" ]]; then
  echo "Lot 32 : $LOT32_SOUS image(s) sous cosinus embedding 0,99 — critère B non tenu."
  echo "Corpus 3 600 + rappel : mesure informative uniquement (voir criteres-pretraitement-image.md)."
fi

if [[ ! -f "$DONNEES/embeddings-swift-pretraitement-fp16.bin" ]]; then
  echo "Encodage corpus (concurrence 4)…"
  /usr/bin/time -p "$BIN" --mode corpus_embeddings --donnees "$DONNEES" --modele "$MODELE" --concurrence 4
else
  echo "Embeddings corpus déjà présents : $DONNEES/embeddings-swift-pretraitement-fp16.bin"
fi

echo "Rappel fr/en (informatif)…"
"$ETAPE1/venv/bin/python" "$DOCS/comparer-rappel-pretraitement-swift.py"

echo "Bilan : $DOCS/resultats-pretraitement-image.md"