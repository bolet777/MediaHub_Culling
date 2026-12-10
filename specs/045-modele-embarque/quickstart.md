# Quickstart : slice 045 (validation, pas implémentation)

## A. Préparer le paquet source (une fois par machine)

1. Produire ou copier un paquet **v2** complet (image + texte + tokenizer), même procédure que [042 quickstart § B](../042-recherche-par-contenu/quickstart.md) + manifeste texte v2 ([043 quickstart](../043-recette-image-v2/quickstart.md)).

2. Installer dans le cache hors Git (copie réelle, pas un lien — `.build/` peut être nettoyé) :

```bash
mkdir -p .vendor/semantic-msiglip-paquet-v2
cp -cR .build/culling-042-paquet-demo/. .vendor/semantic-msiglip-paquet-v2/
# ou, si cp -c n'est pas disponible : ditto .build/culling-042-paquet-demo/ .vendor/semantic-msiglip-paquet-v2/
```

3. Vérifier : `git check-ignore -v .vendor/semantic-msiglip-paquet-v2` doit lister `.gitignore` ; les deux manifestes sont présents ; `pairedImageVectorSpaceID` v2 dans le manifeste texte ; les SHA du manifeste correspondent aux fichiers (`swift build -c debug --product SemanticPackageTool && "$(swift build -c debug --show-bin-path)/SemanticPackageTool" verify .vendor/semantic-msiglip-paquet-v2`).

**Mode `--isolated` de `run-app.sh`** : `CULLING_SKIP_EMBED_SEMANTIC_MODEL=1` — le bundle `com.mediahub.MediaHubCulling.test` sous `.build/app-test/` est assemblé **sans** copie du paquet (~720 Mo). Les tests `RunAppScriptTests` / `InstallAppScriptTests` et `embed-semantic-model.sh` s'appuient sur ce drapeau ; le build de développement normal exige toujours une source valide.

Surcharge : `export MEDIAHUB_SEMANTIC_MODEL_SOURCE=/chemin/vers/paquet`

## B. Build avec modèle embarqué (après implémentation)

```bash
./Scripts/run-app.sh --build
# ou
./Scripts/install-app.sh
```

Échec attendu **avant** implémentation ou sans `.vendor/…` : message source absente.

Après implémentation :

```bash
du -sh .build/app/MediaHubCulling.app
ls -la .build/app/MediaHubCulling.app/Contents/Resources/SemanticModelBundle/
```

## C. Validation fonctionnelle (manuel)

1. **Install fraîche** : renommer ou vider `~/Library/Containers/com.mediahub.MediaHubCulling/.../SemanticModel` (sandbox) **ou** utiliser un clone neuf de conteneur — prudence : ne pas détruire un catalogue de prod.
2. Lancer l'app ; mode **Contenu** : pas d'import requis ; état prêt.
3. Bibliothèque de test ; lancer analyse ; recherche après quelques vecteurs.

## D. Mesures Release (après implémentation)

Voir [measures.md](measures.md) — commandes opt-in à documenter dans les tâches T0xx.

## E. Tests automatisés

```bash
swift test   # doit rester vert sans paquet .vendor
swift test --filter EmbedSemanticModelScriptTests
# Opt-in paquet réel (inchangé)
MEDIAHUB_SEMANTIC_MODEL_ROOT=.vendor/semantic-msiglip-paquet-v2 \
  swift test --filter ContentSearchRealModelOptInTests
```

## F. Migration (scénario)

1. Avec une build **042/043** : importer paquet dans Application Support ; analyser quelques photos (vecteurs v2).
2. Mettre à jour vers build 045 avec **même** paquet embarqué (même `packageID`).
3. Vérifier : couverture analysée inchangée ; pas de réanalyse forcée.