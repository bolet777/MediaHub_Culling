# 01 — Étude de l'existant : MediaHub, MediaHub_Timeline, Facet, digiKam

Étude réalisée le 2026-12-01, en lecture seule, et complétée le même jour par une seconde passe sur les mots-clés, les personnes et la lecture de `.mediahub/`. Aucun des projets n'a été modifié, lancé, installé ou migré. Aucune base réelle, aucune photo, aucun sidecar et aucun fichier `.mediahub/` réel n'a été ouvert : les schémas viennent uniquement du code et de la documentation.

## Versions examinées

| Projet | Emplacement local | Branche et commit | Version |
|---|---|---|---|
| MediaHub (Core + CLI + MediaHubUI) | `/Volumes/Photos/_DevTools/MediaHub` | `master` @ `8b078cb` (2026-11-18) | `VERSION` 1.4.1 |
| MediaHub_Timeline | `/Volumes/Photos/_DevTools/MediaHub_Timeline` | `main` @ `d2e1316` (2026-06-16) | `VERSION` 0.2.0 |
| Facet | `/Users/cyril/Documents/2-DEV/facet` | `fix/digikam-cli-config` @ `2dadc48` (2026-12-01) | 1.31.0 (`pyproject.toml:20-21`) |

Un seul dépôt local existe pour chacun des deux projets MediaHub ; il n'y avait donc pas d'ambiguïté sur le dépôt actif. MediaHubUI n'a pas de dépôt propre : c'est une cible du paquet SwiftPM `MediaHub`.

Note sur Facet : la branche indiquée est celle du début de l'étude. À 12:33:50, le journal git du dépôt montre un passage sur `master` suivi d'une fusion en avance rapide vers ce même commit `2dadc48`. Cette opération est extérieure à l'étude, qui n'a exécuté sur ce dépôt que des commandes git de lecture. Le contenu examiné est identique.

Niveau de vérification :

- les références `fichier:ligne` vers MediaHub, Timeline et Facet ont été relues directement dans le code. La seconde passe a recontrôlé toutes celles que la première version marquait *(non relu)*, ici et dans [02-architecture.md](02-architecture.md), ainsi qu'une trentaine d'autres. Trois numéros de ligne ont été corrigés. Plus aucune référence ne porte ce marquage ;
- les informations sur digiKam (section 4) viennent du code source public de digiKam (branche `master`, consultée en ligne le 2026-12-01) et de son manuel en ligne (version 9.3.0). Elles sont citées par fichier et par fonction, sans numéro de ligne. **La version de digiKam installée, sa configuration et son catalogue n'ont pas été examinés** ;
- ce qui reste incertain est signalé comme tel dans le texte.

---

## 1. MediaHub (Core, CLI, MediaHubUI)

### Architecture

Un paquet SwiftPM unique (`Package.swift`, macOS 14, swift-tools 5.9) avec trois produits :

- `MediaHub` : bibliothèque Core, sans dépendance tierce (lie le framework Photos) ;
- `mediahub` : CLI (swift-argument-parser) ;
- `MediaHubUI` : application SwiftUI, cible exécutable, donc non importable par un autre paquet.

Le contrat du projet (`docs/AI_CONTEXT.md`) impose : logique métier dans le Core, interface en simple orchestratrice, écritures atomiques, déterminisme, développement par tranches Spec-Kit.

### Modèle de données : des fichiers JSON, aucune base

MediaHub ne contient **aucune base SQLite, Core Data ou SwiftData** (recherche dans `Sources/` et `Package.swift`). C'est un principe constitutionnel : « no proprietary containers or embedded databases » (`CONSTITUTION.md` §4.3). L'état d'une bibliothèque vit dans son dossier `.mediahub/`, inventorié dans `docs/dev/JSON_ARTIFACTS.md`, qui qualifie ces fichiers de « part of the product contract ».

| Artefact | Chemin | Contenu utile au culling |
|---|---|---|
| Identité | `.mediahub/library.json` | `libraryId` (UUID v4 stable aux déplacements), `version`, `libraryFormatVersion`, `minimumMediaHubVersion`, `rootPath` (peut être périmé) — `Sources/MediaHub/LibraryMetadata.swift:14-41` |
| Index de référence | `.mediahub/registry/index.json` | par fichier : `path` relatif normalisé, `size`, `mtime`, `hash` facultatif `sha256:<hex>` — `Sources/MediaHub/BaselineIndex.swift:179-206` ; versions `1.0` et `1.1` — `BaselineIndex.swift:32` |
| Autres | sources, détections, imports, quarantaine, historique | sans objet pour le culling |

### Bibliothèques, médias, identifiants

- **Bibliothèque** : un dossier contenant `.mediahub/library.json` (`LibraryStructure.swift:11-26`), organisé en `AAAA/MM`. Identifiant : `libraryId`, généré par `LibraryIdentifierGenerator` (`LibraryIdentifier.swift`).
- **Média** : une entrée d'index. Il n'existe pas d'identifiant propre au média : la clé est le chemin relatif. Le hachage de contenu SHA-256 (`ContentHashing.swift:59-112`) est facultatif et sa couverture peut être partielle (`BaselineIndex.swift:164-175`).
- **Formats** : `MediaFileFormat` (`SourceScanning.swift:65-91`) reconnaît JPEG, PNG, HEIC, TIFF, GIF, WebP et sept extensions RAW (`cr2, nef, arw, dng, raf, orf, rw2`). `cr3` n'y figure pas.
- **Dates** : `TimestampExtractor` lit `DateTimeOriginal` par ImageIO, avec repli sur la date de modification (`TimestampExtraction.swift:56-149`). Aucune date n'est stockée dans l'index.
- **Rapprochement après déplacement de bibliothèque** : `LibraryRelocateService.validateRelocate` compare le `libraryId` (`LibraryRelocateService.swift:34-49`).
- **Compatibilité** : `LibraryOpener` refuse une bibliothèque dont `minimumMediaHubVersion` dépasse la version du Core lié (`LibraryOpening.swift:355-376`) ; `BaselineIndexLoader` renvoie `.invalid("unsupported_version: …")` pour un index inconnu (`BaselineIndex.swift:598-623`).

### Points d'attention relevés dans le code

1. **Le chemin relatif n'est pas durable.** MediaHub déplace des fichiers : reclassement par date EXIF (`ExifDateReclass.swift:301-384`), transfert entre bibliothèques (`LibraryMediaTransferService.swift:182`), quarantaine (`QuarantineService.swift:376`). Une décision de tri attachée à `libraryId:cheminRelatif` serait perdue.
2. **`LibraryOpener.openLibrary(at:)` peut écrire.** Si la structure est invalide et qu'un format hérité est détecté, il adopte le dossier et crée `.mediahub/library.json` (`LibraryOpening.swift:388-399`, `194-238`). Timeline s'en protège en vérifiant d'abord la présence du marqueur (`MediaHub_Timeline/.../LibraryManager.swift:63` puis `:87`). Les lectures `LibraryMetadataReader.readMetadata` et `BaselineIndexLoader.tryLoadBaselineIndex` sont, elles, sans écriture.
3. **Les écritures d'index sont atomiques** (fichier temporaire puis renommage, `BaselineIndex.swift:485-571`). Un lecteur voit l'ancienne ou la nouvelle version, jamais un fichier partiel. Il n'y a aucun verrou entre processus.
4. **Deux numéros de version coexistent** : `VERSION` (1.4.1, version commerciale de l'app) et `MediaHubVersion.currentVersion = "1.0.0"` (`MediaHubVersion.swift:16`), seul utilisé pour la compatibilité des bibliothèques.
5. **Pas d'étiquettes de version git** exploitables (seulement `s07-baseline-index` et `milestone-device-sources-backend`) : un épinglage se fait par révision.

### Lecture de l'index : ce que fait exactement le code

- Le chemin de lecture se réduit à un test d'existence, une lecture du fichier en mémoire et un décodage JSON (`BaselineIndex.swift:392-414`). `BaselineIndexLoader.tryLoadBaselineIndex` est documenté « READ-ONLY and never creates or modifies the index » et renvoie `valid`, `absent` ou `invalid` avec un motif (`BaselineIndex.swift:590-623`). `LibraryMetadataSerializer.read` suit le même schéma (`LibraryMetadata.swift:253-260`).
- Les écritures sont dans des types distincts : `BaselineIndexWriter` (`BaselineIndex.swift:420`), `LibraryMetadataSerializer.write` (`LibraryMetadata.swift:224-237`), `LegacyLibraryAdopter.adopt` (`LibraryOpening.swift:194-238`).
- Le contrôle de version est une appartenance stricte à l'ensemble `{"1.0", "1.1"}` (`BaselineIndex.swift:32`, `:345-348`). Un futur index `1.2`, même simplement enrichi, serait refusé en bloc par le Core actuel.
- L'index est un tableau unique, chargé d'un seul tenant. Chaque entrée porte `path`, `size`, `mtime` (texte ISO 8601) et `hash` facultatif (`BaselineIndex.swift:179-222`).
- Le hachage porte sur **tous les octets du fichier**. Une modification de métadonnées embarquées, par exemple l'ajout d'un mot-clé par digiKam, change donc ce hachage, et l'entrée d'index reste périmée jusqu'à la prochaine mise à jour par MediaHub.
- L'index ne recense que les extensions de `MediaFileFormat` (`SourceScanning.swift:65-91`) : images et vidéos. Les sidecars `.xmp` et les extensions absentes de la liste, comme `cr3`, n'y figurent pas.
- Le Core contient aussi une identité par pixels : `DecodedPixelIdentity.hashPrimaryImage` calcule un SHA-256 des pixels décodés après orientation, en lecture seule (`DecodedPixelIdentity.swift:15-37`). C'est un précédent utile, mais coûteux (décodage complet) et sensible à un changement d'orientation EXIF.

### Sidecars

Seul le reclassement par date déplace les sidecars avec l'image : `nom.ext.xmp`, `nom.xmp` et `nom.aae` (`ExifDateReclass.swift:234-241`, `:331-340`). Le transfert entre bibliothèques et la quarantaine ne déplacent que le fichier média ; aucune autre mention de sidecar n'existe dans `Sources/`. Un sidecar peut donc se retrouver séparé de son image après ces opérations.

### Ce qui n'existe pas dans MediaHub

- Tags, notes, étoiles, albums, collections : explicitement hors périmètre (`README.md` « Explicitly Out of Scope » : « Metadata enrichment (tags, faces, albums) »).
- Cache de vignettes persistant : `ThumbnailLoader` (`Sources/MediaHubUI/ThumbnailLoader.swift:15-25`) est un acteur interne à l'exécutable, avec un cache mémoire de 128 entrées.
- Registre partagé des bibliothèques : la liste est dans les `UserDefaults` du conteneur sandbox de MediaHubUI, sous la clé `mediahub.ui.libraryList` (`UIPersistenceService.swift:7-22`). Chaque entrée contient un chemin, un nom, le `libraryId` et un signet de sécurité propre à MediaHubUI (`DiscoveredLibrary.swift:3-16`). Ce stockage est privé, sans format publié, et ses signets sont inutilisables par une autre application.
- Schéma d'URL, types de documents, groupe d'applications : aucun (`MediaHubUI.entitlements` : sandbox, USB, fichiers choisis par l'utilisateur en lecture-écriture). L'interface ne sait que révéler dans le Finder ou ouvrir avec l'app par défaut.
- Licence : pas de fichier `LICENSE` ; le README indique « License: To be determined ».

### Réutilisable

Le produit `MediaHub` est un **module partagé réel**, déjà consommé par Timeline. API en lecture utiles : `LibraryMetadataReader`, `BaselineIndexLoader`, `IndexEntry`, `MediaFileFormat`, `TimestampExtractor`, `LibraryRelocateService`, `MediaHubVersion.compareVersions`, ainsi que `ProgressUpdate` et `CancellationToken` (`Progress.swift`). Le même module expose aussi publiquement toutes les API d'écriture (import, quarantaine, adoption). L'architecture retient finalement un décodeur propre à Culling plutôt que ce module : voir [02-architecture.md](02-architecture.md), section 4.

---

## 2. MediaHub_Timeline

### Architecture

Paquet SwiftPM (`Package.swift`) : `MediaHubTimelineCore` (bibliothèque) et `MediaHubTimeline` (app SwiftUI). Dépendance obligatoire au dépôt voisin par `.package(path: "../MediaHub")`. Application en lecture seule, sandboxée avec accès en lecture aux fichiers choisis (`Config/MediaHubTimeline.entitlements`). Règles : `docs/AI_CONTEXT.md`, `.cursor/rules/timeline.mdc`, cahier des charges `CDC.md`.

### Modèle de données

- `TimelineMediaItem` (`Models/TimelineMediaItem.swift`) : clé `"\(libraryId):\(relativePath)"`, date de capture, `mtime`, URL absolue, métadonnées textuelles libres.
- `TimelineLibraryEntry` (`Models/TimelineLibraryEntry.swift`) : chemin, nom, `libraryId`, signet de sécurité, état d'accès.
- Liste des bibliothèques : `libraries.json` dans le dossier Application Support du conteneur (`Infrastructure/TimelineBookmarkStore.swift:19-24`).
- Cache des dates : un fichier JSON par bibliothèque, invalidé par l'empreinte `(libraryId, index.lastUpdated, entryCount)` (`Infrastructure/TimelineDateCacheStore.swift:37-75`, `Core/TimelineIndexBuilder.swift:76-83`).
- Vignettes : `ThumbnailCacheMem`, cache mémoire de 1000 images en 150 px, décodées par ImageIO ou AVFoundation (`Core/ThumbnailCacheMem.swift`). Rien n'est persisté.

### Ce que Timeline apporte comme précédent

- Le **modèle d'intégration** : lier le Core `MediaHub`, n'utiliser qu'une liste fermée d'API de lecture (`CDC.md` §8.3), interdire les API d'écriture (§8.4), garder ses propres données dans son espace applicatif.
- Le recours à AppKit là où SwiftUI ne suffit pas : ruban horizontal en `NSScrollView` (`UI/Timeline/RibbonHorizontalScrollView.swift:64-108`), clavier par moniteur d'événements (`UI/Timeline/KeyboardShortcutHandlers.swift:35`).
- Le constat, écrit dans le CDC, que les primitives d'interface de MediaHubUI ne sont pas partagées : l'extraction d'un module `MediaHubUIPrimitives` y est citée comme option future, hors périmètre (`CDC.md` §8.2).

### Ce qui n'existe pas dans Timeline

Tags, albums, IA et écriture en bibliothèque sont exclus (`CDC.md` §5.2). Pas de schéma d'URL ni de gestion d'ouverture de fichier : on ne peut pas, aujourd'hui, demander à Timeline d'afficher un média donné. Pas de fichier `LICENSE`. Son cache de dates est privé à son conteneur sandbox et son format est interne.

---

## 3. Facet

### Nature du projet

Outil Python d'analyse et de notation de photos, avec une CLI, un serveur FastAPI et un client web. Le dépôt local est un **fork** (`origin` = `bolet777/facet`) du projet amont `ncoevoet/facet`. La branche courante a 71 commits d'avance et 0 de retard sur la référence locale `upstream/master` (datée du 2026-11-27, sans `fetch`). Ces commits concernent surtout l'installeur macOS (`installer/mac/`) et un connecteur digiKam.

Rythme amont : dix versions mineures entre le 2026-10-21 (v1.22.1) et le 2026-11-25 (v1.31.0). Le projet évolue vite.

Facet **ne fournit pas de SDK autonome**. C'est un paquet installable (`facet-photo`, Python ≥ 3.10, scripts `facet`, `facet-viewer`, `facet-db`, `facet-tag`, `facet-doctor` — `pyproject.toml:186-191`), mais centré sur son application : importer `facet.py` modifie des variables d'environnement et la configuration de journalisation (`facet.py:21-46`).

### Base de données

- SQLite uniquement. Chemin : variable `DB_PATH` ou option `--db` (`db/connection.py:15`, `cli_args.py:525-526`).
- Connexions en écriture : `journal_mode = WAL`, `busy_timeout = 5000` (`db/connection.py:130-149`). Connexion en lecture seule disponible : URI `?mode=ro` (`db/connection.py:166-169`).
- Version de schéma : `SCHEMA_VERSION = 1` dans `PRAGMA user_version`, complétée par un balayage additif de colonnes (`db/schema.py:1426-1466`). Une base plus récente que le code ne produit qu'un avertissement.
- Verrou entre processus : `<dossier de la base>/.facet_cache/library.lock` (`facet.py:1561-1575`). Facet n'écrit donc pas à côté des photos pour se verrouiller.
- Facet documente lui-même les pièges de lecture d'une base WAL tierce et choisit la copie privée cohérente (`processing/sqlite_readonly.py:1-36`).

### Identité des photos

La clé primaire d'une photo est son **chemin absolu** : `('path', 'TEXT PRIMARY KEY')` (`db/schema.py:24`). S'y ajoutent `file_size` et un hachage perceptuel `phash`, mais aucun hachage de contenu ne sert d'identité. Un déplacement de fichiers ou un point de montage différent impose une commande explicite de rattachement (`db/relink.py:477`). Des « actifs logiques » regroupent explicitement RAW et JPEG dans deux tables dédiées (`db/logical_assets.py:1-33`).

### Décisions, tags et provenance dans Facet

- Décisions utilisateur sur la ligne photo : `star_rating`, `is_favorite`, `is_rejected`, `is_kept` (`db/schema.py:154-158`) ; variante par utilisateur dans la table `user_preferences` (`db/schema.py:971-974`, `:1683`).
- Tags IA : colonne `photos.tags` et table `photo_tags`. Tags manuels : table `photo_manual_tags` avec `source IN ('user','xmp')` (`db/schema.py:631`). Tags digiKam : tables séparées (`db/digikam.py:74-131`), présentes dans le fork et absentes de `upstream/master`.
- Provenance par photo : `scoring_model`, `config_version`, `scanned_at` ; par visage : `embedding_model` (`db/schema.py:264`).

### Mots-clés, personnes et digiKam vus par Facet

Facet sépare déjà trois origines de tags, ce qui confirme l'intérêt de la séparation. Mais il ne fournit pas la lecture dont MediaHubCulling a besoin :

| Sujet | Ce que fait Facet | Référence | Conséquence pour Culling |
|---|---|---|---|
| Lecture de mots-clés | uniquement dans les **sidecars**, champs `dc:subject` et `lr:hierarchicalSubject` ; jamais dans l'image | `processing/xmp_import.py:106-113`, `:229-230` | la lecture dans les images reste à écrire |
| Casse | les mots-clés à plat importés sont mis en minuscules, 64 caractères au plus | `docs/INTEROP.md:229` | « Architecture » y devient « architecture » : à ne pas reproduire |
| Hiérarchie | un nom à plat contenant `/` ou `\|` ne crée pas de hiérarchie ; deux tags de même nom dans deux branches restent distincts | `docs/INTEROP.md:240`, `docs/DIGIKAM.md:110` | règle reprise |
| Écriture de mots-clés | à l'export, Facet écrit dans `dc:subject` ses tags IA, puis les tags manuels, puis les noms de personnes, avec un marqueur de propriété `facet:KeywordState` | `docs/INTEROP.md:228`, `processing/xmp_export.py:296-309`, `processing/xmp_keywords.py:1-30` | un fichier passé par cet export contient des tags IA parmi les mots-clés ; le marqueur permet de les reconnaître |
| Zones de visage | export seulement, au format MWG, zone normalisée centrée ; jamais relues | `processing/xmp_export.py:133-158`, `docs/INTEROP.md:255` | aucune lecture de régions à reprendre |
| Catalogue digiKam (fork) | ne lit que les affectations de tags (`ImageTags`) ; les tags de personnes sont traités comme des tags ordinaires ; **aucune zone de visage** (`ImageTagProperties` n'apparaît nulle part dans le dépôt) | `processing/digikam_import.py:312-318`, `docs/DIGIKAM.md:80` | le connecteur ne répond pas au besoin « Personnes » |
| Tags techniques digiKam | exclus d'après la propriété `internalTag` et la chaîne de parents, jamais d'après le nom | `processing/digikam_import.py:113-178` | règle reprise |
| Accès au catalogue | refus si digiKam est ouvert ; copie privée dans un dossier temporaire ; ouverture de la copie en lecture seule ; rien n'est créé à côté de la source | `docs/DIGIKAM.md:86-100`, `processing/sqlite_readonly.py:1-36` | méthode reprise, sans copier le code |
| Tests | catalogue digiKam synthétique construit dans les tests | `tests/test_digikam_connector.py:44` | précédent pour des fixtures sans catalogue réel |

### Interfaces existantes pour un pilote externe

| Interface | Existe | Référence |
|---|---|---|
| Analyse d'un dossier ou de fichiers en CLI, base et configuration choisies | oui | `cli_args.py:90`, `:523-526` ; `FACET_CONFIG` (`config_resolve.py:24`) ; `FACET_MODELS_DIR` (`models/weights.py:35-41`) |
| Progression lisible par machine | oui : lignes `@FACET_PROGRESS {json}` sur la sortie standard, une par seconde, phases `gather, scoring, bursts, tagging, vec, done` | `processing/progress.py:13-47` |
| Erreurs par fichier | oui : table `scan_failures`, exécutions dans `scan_runs` | `processing/scan_state.py:1-8`, `:53-64`, `:96-101` |
| Annulation | oui : Ctrl+C marque l'exécution `interrupted`, code de sortie 130 | `facet.py:1822-1826`, `docs/COMMANDS.md:44` |
| Reprise | oui : `--resume`, `--retry-failed` ; les photos déjà en base sont sautées | `cli_args.py:118-123`, `processing/scorer.py:3171` |
| Une seule passe | oui : `--pass quality\|tags\|composition\|faces\|embeddings\|…` | `cli_args.py:105-109` |
| Export JSON des résultats | partiel : `--export-json` ne contient que chemin, date, catégorie, tags IA, appareil, objectif et scores ; ni visages, ni groupes de rafales | `facet.py:4751-4785`, `metric_columns.py:7-10` |
| Manifeste JSON versionné | oui, conçu pour Lightroom : version 2 avec `burst_group_id`, notes, tags | `processing/xmp_export.py:1453`, `docs/INTEROP.md:74-76` |
| Analyse sans écrire en base, avec résultat JSON | **non** : `--dry-run` analyse un échantillon et n'affiche qu'un tableau de journal | `cli_args.py:110-117` |
| API HTTP | oui, mais non versionnée (`/api/...`, pas de `/api/v1`), authentifiée, écoute par défaut sur `0.0.0.0:5000`, sans engagement de stabilité | `viewer.py:28-30`, `api/routers/scan.py:454` |
| Greffons Python | oui : `on_score_complete`, `on_new_photo`, `on_burst_detected`, `on_high_score` | `plugins/__init__.py:5-6` |
| Vignettes | BLOB dans la base, 640 px par défaut | `db/schema.py:126`, `storage/__init__.py:23-27` |

### Écritures hors de sa base

Par défaut, une analyse n'écrit que dans la base Facet. Écrivent ailleurs, sur demande explicite seulement : `--export-sidecars` (fichiers XMP à côté des images), `--embed-originals` (écriture dans les originaux, `cli_args.py:448`), le greffon Lightroom. Le connecteur digiKam du fork lit le catalogue par copie privée et n'y écrit jamais (`processing/digikam_import.py:1`). MediaHubCulling ne devra invoquer aucune de ces commandes d'écriture.

### Empaquetage macOS

Deux lignées coexistent dans le fork :

- amont, `macos/` : interpréteur python-build-standalone et `uv` embarqués, lanceur Swift, Apple Silicon uniquement (`macos/build-app.sh:31`, `:63`). L'environnement, les modèles, la configuration et la base sont créés sous `~/Library/Application Support/Facet` (`macos/facet_mac.py:56`), avec `HF_HOME` et `TORCH_HOME` redirigés (`:89-90`). C'est un précédent d'isolation par variables d'environnement.
- fork, `installer/mac/` : application WKWebView autour d'un environnement Python local. C'est vraisemblablement l'origine de `/Applications/Facet.app`, qui n'a pas été examinée.

### Licences

- Code Facet : **MIT**, © 2026 Nicolas Coevoet (`LICENSE:1-5`). Réutilisation permise avec conservation de la notice.
- Modèles : Facet tient un registre (`licensing.py:1-34`) publié dans `docs/THIRD_PARTY_MODELS.md`. Deux familles utilisées **par défaut** interdisent l'usage commercial :
  - **pyiqa** (TOPIQ, LIQE, etc.) : code PolyForm Noncommercial 1.0.0, poids CC BY-NC-SA 4.0 ;
  - **InsightFace buffalo_l** : poids réservés à la recherche non commerciale.
- Un mode `licensing.mode: commercial` (`FACET_LICENSING_MODE`) ne charge que des composants permissifs : Q-ReAlign (qualité et esthétique), YuNet et SFace (visages), SigLIP 2 ou OpenCLIP (embeddings), MediaPipe (yeux, sourire).
- Statut « incertain » selon Facet : tête esthétique CLIP-MLP, SAMP-Net, U2-Net-P.
- Les poids ne sont pas dans le dépôt : ils sont téléchargés à la première analyse, de 4,7 Go à 19,3 Go selon le profil (`docs/INSTALLATION.md:304-306`, `:769-794`).

Le détail par fonction d'analyse est dans [02-architecture.md](02-architecture.md), section 7.

---

## 4. digiKam : ce que le logiciel peut écrire

Cette section décrit ce que digiKam **sait** écrire, d'après son code et son manuel. Elle ne dit rien de ce que contiennent réellement les photos de la bibliothèque : cela reste à vérifier (voir [03-plan.md](03-plan.md), section 5).

Sources : dépôt `invent.kde.org/graphics/digikam`, branche `master`, fichiers cités ci-dessous ; manuel en ligne, page « Metadata Settings ».

### L'écriture dans les fichiers est désactivée par défaut

Dans le code actuel, toutes les options « écrire cette information dans les métadonnées » valent `false` par défaut, dont `Save Tags` et `Save FaceTags`. S'y ajoutent : écriture dans les RAW désactivée, mode d'écriture « image seule », lecture des sidecars désactivée (`metaenginesettingscontainer.cpp`, fonction `readFromConfig`).

Conséquence : avec les réglages par défaut, les mots-clés, les noms et les zones de visage n'existent **que dans le catalogue digiKam**. Ils ne sont dans les fichiers que si l'option correspondante a été activée, et seulement pour les photos enregistrées depuis. Les valeurs par défaut des versions plus anciennes n'ont pas été vérifiées.

### Mots-clés

Par défaut, digiKam lit et écrit les tags dans huit champs, dans cet ordre de priorité (`dmetadatasettingscontainer.cpp`, fonction `defaultTagValues`) :

| Champ | Forme | Séparateur |
|---|---|---|
| `Xmp.digiKam.TagsList` | chemin hiérarchique | `/` |
| `Xmp.MicrosoftPhoto.LastKeywordXMP` | chemin hiérarchique | `/` |
| `Xmp.lr.hierarchicalSubject` | chemin hiérarchique | `\|` |
| `Xmp.mediapro.CatalogSets` | chemin hiérarchique | `\|` |
| `Xmp.acdsee.categories` | chemin hiérarchique, format propre | `/` |
| `Xmp.dc.subject` | mot-clé à plat | sans objet |
| `Iptc.Application2.Keywords` | mot-clé à plat | sans objet |
| `Exif.Image.XPKeywords` | mots-clés à plat | `;` |

Un même tag est donc écrit plusieurs fois, sous des formes différentes. La liste est modifiable par l'utilisateur dans les réglages avancés de digiKam.

### Personnes et zones de visage

Quand « Face Tags » est activé, digiKam écrit deux structures XMP (`dmetadata_faces.cpp`, fonction `setItemFacesMap`) :

| Structure | Contenu |
|---|---|
| `Xmp.mwg-rs.Regions` (Metadata Working Group) | par visage : `Name`, `Type` = `Face`, `Area` avec `x`, `y` (centre), `w`, `h` et `unit` = `normalized` ; plus `AppliedToDimensions` en pixels |
| `Xmp.MP.RegionInfo` (Microsoft Photo) | par visage : `PersonDisplayName` et `Rectangle` sous la forme « x, y, l, h », coin supérieur gauche, valeurs de 0 à 1 |

Points vérifiés dans le code :

- **Seuls les visages confirmés sont écrits** (`metadatahub.cpp`, fonction `writeFaceTagsMap`). Les suggestions non confirmées, les visages inconnus et les visages ignorés restent dans le catalogue.
- **Nom sans zone** : un tag de personne affecté à l'image sans zone de visage est écrit dans la seule structure Microsoft, avec un nom et sans rectangle (même fonction). À la lecture, digiKam accepte ce cas (`dmetadata_faces.cpp`, fonction `getItemFacesMap`).
- **Orientation** : avant écriture, digiKam ramène la zone au repère de l'image **telle qu'elle est stockée**, avant application de l'orientation EXIF (`TagRegion::reverseToOrientation`) ; à la lecture, il fait l'opération inverse (`itemscanner_photo.cpp`, fonction `commitFaces`). Le comportement des anciennes versions et des autres logiciels n'a pas été vérifié.
- **Double présence** : confirmer un visage affecte aussi le tag de la personne à l'image comme un tag ordinaire (`facetagseditor.cpp`, fonctions `confirmName` et `addNormalTag`). Si l'écriture des tags est activée, le nom figure donc aussi parmi les mots-clés.
- **Branche des personnes** : par défaut, les tags de personnes sont créés sous un tag parent dont le nom est traduit (« People » en anglais) (`facetags.cpp`, fonction `personParentTag`). On ne peut pas reconnaître une personne au seul nom de la branche.

### Sidecars

Nom par défaut : `nom.ext.xmp`. Avec l'option de compatibilité : `nom.xmp`. D'après la documentation de Facet, digiKam n'essaie pas les deux (`docs/INTEROP.md:191`). Outre l'écriture dans l'image seule, trois modes existent : sidecar seul, image et sidecar, sidecar pour les fichiers non modifiables seulement. Si « lire depuis les sidecars » est coché, digiKam lit le sidecar et **ignore** les métadonnées embarquées (manuel, « Sidecars Settings »).

### Dans le catalogue

- Un tag de personne porte la propriété `person` ; les tags spéciaux portent `unknownPerson`, `unconfirmedPerson` ou `ignoredPerson` (`coredbconstants.cpp`).
- Une zone de visage est une propriété d'association image-tag : `tagRegion` pour un visage confirmé, `autodetectedPerson` pour une suggestion non confirmée, `autodetectedFace` pour un visage non identifié, `ignoredFace` (`coredbconstants.cpp`). La zone est un rectangle en pixels (`tagregion.cpp`, fonction `toXml`), exprimé dans le repère de l'image orientée, à l'inverse des métadonnées.

---

## 5. Synthèse : ce qui existe, ce qui reste à développer

| Besoin de MediaHubCulling | Existe aujourd'hui | À développer |
|---|---|---|
| Mots-clés des images | possiblement dans les fichiers ou sidecars, selon les réglages de digiKam ; sinon dans son catalogue | lecture ImageIO, hiérarchie, dédoublonnage, provenance |
| Personnes | possiblement dans les fichiers (deux formats de régions) ; sinon dans le catalogue digiKam ; **présence non établie** | lecture des régions et des noms ; import facultatif d'un instantané du catalogue |
| Identifiant stable de bibliothèque | oui : `libraryId` dans `.mediahub/library.json` | identifiant propre pour les dossiers hors MediaHub |
| Liste partagée des bibliothèques | non : chaque app garde sa liste dans son conteneur | liste propre à Culling, avec signets de sécurité |
| Références aux images | oui : `index.json` (chemin relatif, taille, date, SHA-256 facultatif) | parcours de dossier autonome, rapprochement après déplacement |
| Identifiant durable de photo | non : chemin relatif (MediaHub, Timeline) ou absolu (Facet) | identifiant interne et empreintes |
| Métadonnées EXIF au-delà de la date | non | extraction ImageIO propre |
| Tags, collections, décisions | non dans la suite ; oui dans Facet, mais dans sa base personnelle | catalogue Culling |
| Vignettes ou caches réutilisables | non : caches mémoire privés ; BLOB internes à Facet | cache disque propre |
| Ouverture d'un média dans une autre app de la suite | non : aucun schéma d'URL | proposition ultérieure côté Timeline et MediaHubUI |
| Module Swift partagé | oui : produit SPM `MediaHub`, qui expose aussi les écritures | petit décodeur de lecture côté Culling ; le Core ne sert qu'aux tests de contrat |
| Moteur d'analyse pilotable | partiellement : CLI isolable, progression, reprise | adaptateur et contrat versionné ; aucun SDK |
| Résultats d'analyse échangeables | partiellement : manifeste v2, export JSON incomplet | export complet via l'adaptateur |
