# Quickstart — slice 046 (mesures et essais manuels)

**Lecture seule** sur les bibliothèques photo. Pas de commit implicite.

## A. Prérequis

- Build tests : `swift build` à la racine du dépôt.
- Modèle v2 : `.vendor/semantic-msiglip-paquet-v2` ou `MEDIAHUB_SEMANTIC_MODEL_ROOT`.
- Espace actif v2 (index `ai_` lié au catalogue).

## B. Jeu d’étiquettes (`MEDIAHUB_REAL_LIBRARY_LABELS`)

Fichier JSON :

```json
{
  "chien": ["2020/03/IMG_0001.jpg", "2021/chien_plage.jpg"],
  "éléphant": [],
  "plage": ["…"]
}
```

- Clés = requêtes testées (texte envoyé au modèle).
- Valeurs = chemins **relatifs** à la racine bibliothèque ; liste vide = requête **volontairement sans** réponse attendue.
- **Ne pas figer le seuil** tant que Cyril n’a pas validé ce fichier.

## C. Planche d’étiquetage (T000)

```bash
swift build -c release
swift run -c release Slice046EtiquetageTool \
  --library /Users/cyril/Pictures/TestMediaHubCulling \
  --model /Volumes/Photos/_DevTools/MediaHub_Culling/.vendor/semantic-msiglip-paquet-v2 \
  --queries specs/046-rien-ne-ressort/outils/requetes-defaut.txt
```

Page : `.build/slice046-etiquetage/index.html` — export JSON § B. Catalogue Culling avec index v2 requis (`MEDIAHUB_CULLING_CATALOG_DIRECTORY` optionnel).

## D. Mesures opt-in (outillage)

**Court terme** (bibliothèque test) :

```bash
export MEDIAHUB_WEAK_MATCH_MEASURES=1
export MEDIAHUB_REAL_LIBRARY_ROOT=/Users/cyril/Pictures/TestMediaHubCulling
export MEDIAHUB_SEMANTIC_MODEL_ROOT=/Volumes/Photos/_DevTools/MediaHub_Culling/.vendor/semantic-msiglip-paquet-v2
export MEDIAHUB_REAL_LIBRARY_LABELS=specs/046-rien-ne-ressort/outils/labels-provisoires-046.json
swift test -c release --filter ContentWeakMatchMeasuresOptInTests
specs/046-rien-ne-ressort/outils/agreger-mesures.sh
```

**Long terme** (décision finale) :

```bash
export MEDIAHUB_REAL_LIBRARY_ROOT=/Volumes/Photos/Photos/Librairie_Amateur
# même modèle + étiquettes validées
# exécuter seulement quand l’analyse v2 de toute la bibliothèque est terminée
```

Copier les tableaux produits dans [measures.md](measures.md).

## E. Tests unitaires (doubles, pas de modèle)

```bash
swift test --filter ContentWeakMatchPolicyTests
swift test --filter ContentSearchWeakMatch
```

## F. Essai manuel dans l’application (post-implémentation)

1. Ouvrir une bibliothèque avec **> 20 %** des photos de la vue analysées (v2).
2. Mode Contenu → requête **négative** connue (ex. « éléphant ») → bandeau + grille atténuée ; pas de score.
3. « Afficher quand même » → opacité normale.
4. Requête **positive** étiquetée → pas de bandeau faible.
5. Restreindre la vue ou attendre une faible couverture (< 20 %) → message d’analyse, **pas** « rien ne ressort ».
6. Si E > 200 → « Afficher 200 de plus ».
7. VoiceOver : lire bandeau et bouton.

Cocher [checklists/essai-manuel.md](checklists/essai-manuel.md).