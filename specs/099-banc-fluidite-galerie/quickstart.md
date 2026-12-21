# Quickstart : banc de fluidité de la galerie (099)

## Avant de mesurer

- Secteur branché, écran allumé, session déverrouillée. Le script lance `caffeinate -d -i` ; il affiche l'alimentation.
- La fenêtre du banc s'ouvre devant les autres : ne pas la masquer pendant la mesure.
- Rien n'est demandé en `sudo`. Le cache de vignettes, le catalogue et les bibliothèques habituels ne sont pas touchés.

## Mesures automatiques

```bash
# Toutes les tailles, 3 exécutions, instrumentation allumée (environ 1 h 30)
Scripts/gallery-bench.sh run --sizes 10000,100000,500000 --runs 3 --trace on --endurance 6

# Coût de l'instrumentation : mêmes mesures, éteinte puis allumée
Scripts/gallery-bench.sh run --sizes 100000 --runs 3 --trace both --endurance 2

# Une phase sous Instruments (Time Profiler), sans instrumentation du banc
Scripts/gallery-bench.sh profile --phase content-analysis --size 10000 --seconds 14

# Rapport d'un dossier existant
Scripts/gallery-bench.sh report .build/gallery-bench/<dossier>

# Slice 101 : comparer des versions de l'application dans la même session
swift build --build-tests -c release -Xswiftc -enable-testing && Scripts/gallery-bench.sh save-build base
# … modifier le code, reconstruire, puis :
Scripts/gallery-bench.sh save-build essai
Scripts/gallery-bench.sh run --skip-build --builds base,essai --trace off --runs 3 --sizes 10000 \
  --only name-warm,content-warm,idle,content-idle,name-analysis,content-analysis
```

Les résultats sont dans `.build/gallery-bench/<date>-<étiquette>/` : un fichier JSONL par exécution, `console.log`, `conditions.txt`, `report.md`.

Variables utiles (lancement direct par `swift test -c release -Xswiftc -enable-testing --filter GalleryFluidityMeasureTests`) :

| Variable | Rôle | Défaut |
|---|---|---|
| `CULLING_MEASURE_TESTS=1` | autorise le banc | absent : ignoré |
| `MEDIAHUB_GALLERY_TRACE=1` | instrumentation | éteinte |
| `MEDIAHUB_BENCH_N` | tailles, séparées par des virgules | `10000,100000,500000` |
| `MEDIAHUB_BENCH_ONLY` | phases à exécuter | toutes |
| `MEDIAHUB_BENCH_ENDURANCE` | passages de la série prolongée | 10 |
| `MEDIAHUB_BENCH_SPEED` | vitesse de défilement (pt/s) | 1 600 |
| `MEDIAHUB_BENCH_REAL` | photos réelles par zone | 240 |
| `MEDIAHUB_BENCH_ANALYSIS_RATE` | cadence simulée de l'analyse (photos/s) | 20 |
| `MEDIAHUB_BENCH_OUTPUT` | fichier JSONL | fichier temporaire (chemin affiché au début) |
| `MEDIAHUB_BENCH_PROGRESS_INTERVAL` | intervalle de l'avancement publié (100) ; 0 = chaque avancement | 0,5 s |
| `MEDIAHUB_BENCH_VARIANT` | étiquette de version dans le JSONL (101) | vide |

## Relevé sur la vraie bibliothèque (gestes de l'auteur, 5 minutes)

Le banc ne reproduit ni le trackpad, ni la vraie analyse, ni la vraie photothèque. Ce relevé les couvre. Il ne vide aucun cache et ne demande pas `sudo`.

1. Lancer l'application installée et ouvrir « Librairie ». Attendre la fin de toute analyse en cours, ou la mettre en pause, et le noter.
2. Ouvrir Instruments, modèle « Time Profiler », cible : le processus MediaHub Culling en cours. Ajouter l'instrument « Hitches » s'il est proposé.
3. Enregistrer, puis :
   - 10 s de défilement continu au trackpad en mode « Nom », vers le bas puis vers le haut ;
   - lancer une recherche « Contenu » habituelle, attendre le résultat ;
   - 10 s du même défilement ;
   - si possible, relancer l'analyse et refaire 10 s en « Contenu » puis 10 s en « Nom ».
4. Arrêter, enregistrer le fichier `.trace`, et noter : nombre de photos de la bibliothèque, nombre de résultats, état de l'analyse, écran (intégré ou externe, fréquence), ressenti (fluide, saccadé, à quel moment).

Pour un essai « à froid » sans toucher au cache habituel : `./Scripts/run-app.sh --isolated` construit, sans le lancer, un paquet séparé (`.build/app-test/`) dont l'identifiant diffère : il a son propre conteneur, donc ni catalogue ni vignettes. L'ouvrir depuis le Finder et y ajouter la bibliothèque (lecture seule, case d'écriture décochée). Le cache du système de fichiers, lui, n'est froid qu'après un redémarrage ; sinon le relevé est noté « tiède ».
