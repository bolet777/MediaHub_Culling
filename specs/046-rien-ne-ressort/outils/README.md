# Outils slice 046 (hors `Sources/`)

- `requetes-defaut.txt` : liste de requêtes (une par ligne, `#` = commentaire).
- `labels-provisoires-046.json` : **PROVISOIRES** pour T002 seulement — listes vides ; à remplacer après la planche d’étiquetage.
- `agreger-mesures.sh` : fusionne `.build-measures-draft.md` dans [measures.md](../measures.md) (sections court terme).

## Planche d’étiquetage (T000)

Depuis la racine du dépôt (lecture seule sur les photos ; vignettes dans `.build` uniquement) :

```bash
swift build -c release
swift run -c release Slice046EtiquetageTool \
  --library /Users/cyril/Pictures/TestMediaHubCulling \
  --model /Volumes/Photos/_DevTools/MediaHub_Culling/.vendor/semantic-msiglip-paquet-v2 \
  --queries specs/046-rien-ne-ressort/outils/requetes-defaut.txt
```

Ouvrir : `.build/slice046-etiquetage/index.html` (export JSON format [quickstart.md § B](../quickstart.md)).

Le catalogue Culling doit déjà contenir la bibliothèque (Application Support ou `MEDIAHUB_CULLING_CATALOG_DIRECTORY`) avec un index sémantique v2, sinon `E=0`.