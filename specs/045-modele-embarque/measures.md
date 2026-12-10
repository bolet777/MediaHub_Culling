# Mesures slice 045 — modèle embarqué

## Conditions

- Configuration : **Release** (`CULLING_CONFIGURATION=release ./Scripts/run-app.sh --build`)
- Date d'exécution : 2026-12-10
- Code : `6cb8009` ([verification.md](verification.md))
- Machine : Mac17,8 (Apple M5 Pro), 64 Gio, macOS 26.7.3 (25G342)
- Paquet source : `.vendor/semantic-msiglip-paquet-v2`
- Paquet mesuré pour M2–M5 : `MediaHubCulling.app/Contents/Resources/SemanticModelBundle` du `.app` Release (mêmes octets ; `packageID` `f3355dde8fac888edce2d435f743eaa3184dfe45eba96673ee55193732aecd28`)
- Espace actif : `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768`
- Compute Units : **cpuOnly**
- L'application de développement n'était pas lancée : `--build` a écrit le `.app` Release dans `.build/app/` sans quitter une instance en cours.

## M1 — Taille du bundle

`du -sk` (blocs de 1 024 octets), après le build Release.

| Mesure | Valeur | Méthode |
|---|---|---|
| Taille totale `MediaHubCulling.app` | **750,0 Mio** (767 980 Kio) | `du -sk` |
| Dont `Contents/Resources/SemanticModelBundle/` | **721,8 Mio** (739 152 Kio) | `du -sk` |
| Image `image-fp16.mlmodelc` | **176,3 Mio** | `du -sk` |
| Texte `texte-fp16.mlmodelc` | **529,8 Mio** | `du -sk` |
| Tokenizer | **15,6 Mio** | `du -sk` |

## M2 — Premier chargement modèle texte

Test opt-in Release `EmbeddedSemanticPackageMeasuresOptInTests` sur le bundle embarqué. `warmLoad` charge puis relâche. Le chargement à froid est le premier ; le chargement à chaud est le second, fichiers déjà lus.

| Mesure | Valeur | Méthode |
|---|---|---|
| Chargement texte à froid | **0,259 s** | premier `warmLoad` |
| Chargement texte à chaud | **0,018 s** | second `warmLoad` |
| Vérification SHA complète incluse dans ce temps | non | M5 est séparée |

La même passe en debug sur `.vendor/semantic-msiglip-paquet-v2` (lecture seule, arbre inchangé) donnait 0,329 s et 0,014 s.

## M3 — Mémoire (RSS)

| Mesure | Valeur | Méthode |
|---|---|---|
| RSS du processus de test, tokenizer chargé, modèle texte pas encore chargé | **1 414 Mio** | `resident_size` avant `warmLoad` |
| RSS avec le modèle texte chargé | **1 592 Mio** | après `encode`, modèle conservé |
| Écart au chargement du modèle texte | **177 Mio** | différence des deux lignes |
| RSS de l'application Release, fenêtre ouverte, modèle texte non chargé | **938 Mio** | `ps rss` du lancement scripté (voir M5) |

Le pic pendant une recherche avec indexation n'a pas été mesuré : cela demanderait d'analyser la bibliothèque de l'utilisateur.

## M4 — Sandbox / Core ML depuis Resources

| Mesure | Valeur | Méthode |
|---|---|---|
| `MLModel` charge depuis le chemin du bundle Release | **pass** | opt-in Release, `readonly=pass` |
| `codesign --verify --deep --strict` | **pass** | après `run-app.sh --build` Release |

## M5 — Intégrité runtime

| Mesure | Valeur | Méthode |
|---|---|---|
| SHA complet des artefacts manifestés | **0,317 s** | `verifyManifestFingerprints` sur le bundle embarqué |
| Vérification suivante, cache déjà concordant | **0,286 ms** | `verifyEmbeddedPackage` ; marqueur et cache dans un dossier temporaire, poids non relus |
| Lancement jusqu'à modèle prêt (cache absent, conteneur déjà créé) | **0,556 s** | copie re-signée, voir ci-dessous |
| Lancement suivant jusqu'à la fenêtre (cache présent) | **0,838 s** | même copie |
| Premier lancement d'un conteneur inexistant | **4,551 s** | création du conteneur comprise |

Lancement scripté, pas la fenêtre de l'application habituelle. Copie du `.app` Release, identifiant `com.mediahub.MediaHubCulling.measure045`, conteneur distinct. Le catalogue, le journal WAL et `SemanticModel/` de `com.mediahub.MediaHubCulling` n'ont pas changé (dates et tailles identiques avant et après). Le signal « prêt » est l'apparition de `semantic-integrity-cache.json` dans le conteneur de mesure. La copie et ce conteneur ont été retirés après la mesure.

L'écran « Vérification du modèle » dit « moins d'une seconde » : les 0,317 s de SHA et les 0,556 s jusqu'au cache concordent. L'ancienne formulation « environ une seconde » a été retirée.

## M6 — Build embed

| Mesure | Valeur | Méthode |
|---|---|---|
| `run-app.sh --build` Release, compilation à froid et reclonage | **74,84 s** | `/usr/bin/time -p` ; le bundle était déjà dans l'app précédente |
| `run-app.sh --build` Release incrémental, reclonage (sans recopie depuis `.vendor`) | **7,20 s** | second passage |
| `run-app.sh --build` Release incrémental, copie depuis `.vendor` | **7,35 s** | bundle retiré de l'app, puis `--build` |
| Étape `embed-semantic-model.sh` avec copie depuis `.vendor` | **5,42 s** | stage temporaire, pas de bundle déjà installé |
| Étape `embed-semantic-model.sh` en reclonage | **3,00 s** | même digest, `cp -c` depuis l'app |
| Échec sans source | **pass** | `EmbedSemanticModelScriptTests` dans `swift test` (source absente refusée). `.vendor` n'a pas été déplacé |

## Notes

- Les durées ne sont pas des assertions de CI.
- Les lectures d'empreinte sont chaudes : le volume a déjà servi les mêmes fichiers dans la session. 0,317 s pour environ 722 Mio correspond à un débit d'environ 2,3 Go/s.
- M3 « avec le modèle texte chargé » est le processus du test opt-in, pas la fenêtre de l'application.
