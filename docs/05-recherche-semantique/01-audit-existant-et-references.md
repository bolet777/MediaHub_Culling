# Audit de l'existant et des références

Date : 2026-12-08. Lecture seule. Aucun code de production modifié, aucune photo personnelle ouverte, aucune application lancée, aucun poids de modèle téléchargé.

Ce document relève ce qui existe. Les choix sont dans [03-architectures.md](03-architectures.md).

## 1. MediaHub_Culling

**Commit étudié** : `328d8f7104ee529bfab3dd9ead4d37559754cf12` (« feat: simplifier et compacter l'inspecteur droit »). L'arbre de travail portait une modification étrangère à l'étude (`Maquette/decision.png`), laissée telle quelle.

### 1.1 Ce que disent les règles et les documents

| Source | Ce qu'elle dit | Portée pour cette étude |
|---|---|---|
| Constitution 2.10.0, principe I | L'IA est une aide facultative, après un parcours utile sans elle. Une slice donne un résultat visible et utilisable. | La recherche sémantique s'ajoute à la recherche par nom. Elle ne la remplace pas. |
| Principe II | Application native et autonome. Les intégrations sont facultatives. | Un moteur embarqué convient. Un service externe, non. |
| Principe III | Originaux intacts. Collections virtuelles. | L'analyse ne fait que lire les fichiers. |
| Principe IV | Catalogue privé. Familles `src_`, `dk_`, `ai_`, `cull_` jamais confondues. Provenance conservée. Une slice ne crée que les tables et caches qu'elle utilise. Une analyse n'écrase jamais une décision manuelle. | Les vecteurs sont une donnée `ai_`, avec modèle et version. Ils ne deviennent ni mot-clé, ni note, ni décision. |
| Principe V | Travail lourd hors du fil principal, progression et annulation. | S'applique tel quel à l'analyse de fond. |
| Principe VI | Essais sur données synthétiques ou temporaires. Campagne coûteuse seulement après avoir dit le risque et le périmètre minimal. | Le protocole de preuve de concept doit le respecter, ce qui pose la question du corpus ([06](06-preuve-de-concept.md), section 2). |
| Hypothèses ouvertes de la constitution | Moteur Facet, licences des modèles. | Cette étude instruit ces deux hypothèses pour la seule recherche sémantique. |
| `docs/02-architecture.md`, ligne 261 | « la recherche sémantique serait une extension IA » du champ de recherche. | Seule mention antérieure du sujet. |
| `docs/02-architecture.md`, section 7 | Facet piloté comme sous-processus Python isolé. Jamais exécuté. | Voie à comparer, section 2. |
| `Engine/PIN` | « Voie Python non retenue pour la slice 013. Trace conservée. Ne pas installer. » | Précédent : le calcul natif Swift a été préféré une première fois. |
| `specs/README.md`, suivi des chantiers | « Étude d'une IA embarquée » : reportée, non entamée. | Cette étude en couvre une partie : la recherche sémantique. |

### 1.2 Vérification dans le code

| Sujet | Constat | Référence |
|---|---|---|
| Paquet | SwiftPM, outils 5.9, macOS 14 minimum. Cibles `CullingCore`, `CullingMedia`, `MediaHubCulling`. Une seule dépendance tierce : GRDB (à partir de 7.0.0). | `Package.swift:1-23` |
| Identité d'une photo | `src_asset.id` en `AUTOINCREMENT`, jamais réutilisé. Unicité par bibliothèque et chemin relatif normalisé NFC. | `Catalog.swift:73`, `Photo.swift` |
| Identité d'une bibliothèque | Chemin canonique (`last_path`). L'UUID du volume ne sert qu'à un garde-fou. | `Bibliotheque.swift` |
| Empreinte de contenu | Aucune. Ni hachage de fichier, ni empreinte d'image. Les trois niveaux d'identité de `docs/02` ne sont pas construits. | recherche dans `Sources/` |
| Fichier inchangé ? | Comparaison taille et date de modification. | `TechnicalJob.swift:30` |
| Renommage reconnu | La photo retrouvée garde son identifiant : la ligne candidate est supprimée puis réinsérée avec l'ancien `id`. | `CatalogRelocation.swift:500-512` |
| Écritures de l'application | Quand l'application écrit une note ou une décision dans un fichier, elle met à jour `size` et `mtime` dans le catalogue. | `CatalogFileWrite.swift:198`, `CatalogPick.swift:215` |
| Catalogue | `catalog.sqlite`, GRDB `DatabasePool`, dans Application Support. Dix-neuf migrations, de `v1-src-root-src-asset` à `v19-dng-couple`. | `Catalog.swift:43-63`, `73-199` |
| Précédent `ai_` | `ai_technical` : une ligne par photo, sans clé étrangère, avec `formula_id`, `parameter_id`, `input_size`, `input_mtime`, `job_id`, état `ready` ou `failed`. C'est le seul membre de la famille `ai_`. Les tables `ai_run` et `ai_result` de `docs/02` n'existent pas. | `CatalogTechnical.swift:82-103` |
| Découverte | Parcours par `FileManager`, lots croissants de 20 à 500, une transaction par lot, contrôle d'annulation à chaque lot, test de lisibilité par fichier. Les suppressions ne sont appliquées qu'après une découverte complète. | `Discovery.swift:41-70`, `196-240` |
| Indexation incrémentale | `KeywordIndexer` : seconde phase après la découverte. Ne relit que les photos dont l'image ou le sidecar a changé. Lots de 50 ou 0,25 s, une transaction par lot, un point de sauvegarde par photo. Une annulation abandonne le lot non rangé, relu à la passe suivante. Protocole injectable. | `KeywordIndexer.swift:16-82`, `IndexerBatchPolicy.swift:7` |
| Enchaînement | Découverte, puis grille publiée, puis lecture des mots-clés, dans une même portée de travail. Changer de bibliothèque annule la portée. Tous les rappels vérifient la portée. | `MediaHubCullingApp.swift:4463-4517`, `1362` |
| Travail de fond | `WorkScope` (tâches détachées, `cancelAll`), `ConcurrencyLimiter`. | `WorkScheduler.swift:5-78` |
| Décodage | `CGImageSourceCreateThumbnailAtIndex`, orientation appliquée, taille maximale demandée. Lecture d'en-tête sans décodage. | `ImageDecoder.swift:66-92` |
| Vignettes | 512 px, quatre décodages simultanés, cache disque JPEG. Clé : SHA-256 de bibliothèque, chemin, taille, date, taille de vignette. Budgets : 256 Mio décodés, 1 Gio sur disque, purge par récence. | `ThumbnailLoader.swift:21-45`, `ThumbnailCacheBudget.swift:40` |
| Aperçu et vue agrandie | Aperçu 1 600 px. Pleine résolution plafonnée à 100 millions de pixels pondérés. | `PreviewImage.swift:18`, `ViewerImageLoader.swift:79` |
| Rendu d'analyse | Les indicateurs techniques décodent vers du SDR 8 bits, bord long 1 600. Leur identifiant de paramètres inclut la version exacte de macOS. | `AnalysisRenderPolicy.swift:21-60` |
| Formats | jpg, jpeg, heic, heif, png, tif, tiff, gif, webp, dng. | `Photo.swift:79` |
| Couples DNG+JPEG | Deux fichiers, deux identités, une relation réversible (`cull_capture_pair`). Une entrée groupée a l'identité du JPEG. Le JPEG est la représentation initiale. L'entrée groupée n'est publiée que si ses deux membres sont dans le résultat. | `CapturePair.swift:268-296`, `specs/039` FR-003, FR-006, FR-008 |
| Publication de la grille | Vue courante, puis filtres, puis sens du tri, puis entrées. Tout est calculé en mémoire sur les photos de la **seule bibliothèque affichée**. | `MediaHubCullingApp.swift:1836-1869` |
| Recherche actuelle | Champ « Rechercher un fichier… ». Sous-chaîne du nom de fichier, sans casse, 200 caractères au plus, recalcul à chaque frappe. | `FilterBar.swift:20`, `470-481`, `FilterCriteria.swift:77-85`, `MediaHubCullingApp.swift:2655` |
| Filtres | Décisions, étoiles, mot-clé, nom, formats. ET entre catégories, OU dans une catégorie. | `FilterCriteria.swift` |
| Vues | Bibliothèque, mot-clé, collection manuelle, personne, période, note, règle. Une seule à la fois. | `ViewScope.swift:8-24` |
| Tri | Ordre des chemins, ou son inverse exact. Aucun autre critère. | `MediaHubCullingApp.swift:533`, `1858` |
| Accès aux dossiers | Signet de sécurité en lecture seule, signet d'écriture distinct. | `FolderAccess.swift:57-59` |
| Sandbox | `app-sandbox`, `files.user-selected.read-write`, `files.bookmarks.app-scope`. **Aucun droit réseau.** Aucun code réseau dans `Sources/`. | `Config/MediaHubCulling.entitlements` |
| Signature | `codesign` avec l'identité déjà présente ou la première « Apple Development », runtime renforcé, droits appliqués. Pas d'étape de notarisation dans les scripts. | `Scripts/run-app.sh`, `Scripts/install-app.sh` |

### 1.3 Mesures déjà faites dans le dépôt

Ces mesures portent sur des données **synthétiques** de très petites images, sur une seule machine.

| Mesure | Valeur | Source |
|---|---|---|
| Grille | jusqu'à 50 000 photos | `specs/012-large-library-performance/verification.md`, section 5 |
| Découverte et écritures | jusqu'à 20 000 photos | même source |
| Vraie photothèque | aucun essai rapporté | même source, section 7 |
| Mémoire du modèle `AppModel` à grande échelle | non mesurée | `docs/04-analyze-architecture.md`, section 6 |

Conséquence : au-delà de 50 000 photos dans une même bibliothèque, le comportement de l'application elle-même est inconnu, indépendamment de toute recherche sémantique.

### 1.4 Points d'intégration possibles

Description seulement. Rien n'est modifié.

| Besoin | Point d'accroche | Remarque |
|---|---|---|
| Savoir quoi analyser | Requête du même type que `photosNeedingKeywordRead` : photos sans vecteur valide pour leur taille, leur date et l'espace vectoriel actif. | Aucune liste de reprise à tenir. |
| Analyser en fond | Troisième phase après les mots-clés, dans `refreshAccessAndDiscover`, ou coordinateur séparé. | La portée actuelle s'annule au changement de bibliothèque : voir [04](04-fonctionnement-et-experience.md), section 4. |
| Lots, annulation, progression | `IndexerBatchPolicy`, `WorkScope`, `ProgressThrottle`. | Réutilisables tels quels. |
| Décoder | `ImageDecoder.thumbnail(of:maxPixel:)`. | Donne une image orientée, réduite. |
| Provenance et péremption | Colonnes d'`ai_technical`. | Même schéma d'idée : identifiant de modèle, identifiant de paramètres, taille et date d'entrée. |
| Restreindre aux filtres | `recomputeDisplayedPhotos` produit déjà l'ensemble filtré. | Le classement sémantique s'insère après le filtrage, avant `BrowsePublication.entries`. |
| Ordre par pertinence | Le tri actuel ne connaît que les chemins. | Un ordre supplémentaire, actif seulement pendant une recherche sémantique. |
| Mode de recherche | Champ de `FilterBar`. | Le champ actuel filtre à chaque frappe. Un mode distinct est nécessaire. |
| Couples | `BrowsePublication.entries` et `cull_capture_pair`. | Le résultat doit contenir les deux membres pour que l'entrée groupée paraisse (FR-008). |
| Importer un modèle | Sélecteur de fichier système. | Compatible avec le sandbox actuel, sans droit réseau. |

### 1.5 Limites de cet audit

- `MediaHubCullingApp.swift` compte 5 278 lignes. Les sections lues sont celles de la sélection de bibliothèque, de la découverte, des filtres, de la publication de la grille et de la fermeture.
- L'application n'a pas été lancée. Les comportements sont déduits du code et des documents de slice.
- Aucun profil de mémoire ni de temps n'a été pris.

## 2. Facet

### 2.1 Version examinée

| Élément | Valeur |
|---|---|
| Dépôt | `ncoevoet/facet` |
| Commit examiné | `9925208059cf9e65be76846a2088404fa83c3057` (2026-12-07, tête de `master` le 2026-12-08) |
| Version déclarée | 1.32.1 (`pyproject.toml:21`). Dernière version publiée : v1.32.0, 2026-12-01. |
| Licence du code | MIT, © 2026 Nicolas Coevoet (`LICENSE`) |
| Copie locale | Fork `bolet777/facet`, commit `2dadc48`. Sa branche amont suivie date du 2026-11-27. La lecture a porté sur l'amont à jour, par l'API GitHub, sans installer ni exécuter. |

### 2.2 Recherche sémantique dans le code

| Sujet | Constat | Référence au commit examiné |
|---|---|---|
| Modèle par défaut | `google/siglip2-so400m-patch16-naflex`, 1 152 dimensions, par `transformers`. Profils 12, 16 et 24 Go de mémoire graphique. | `config/scoring_config.default.json`, bloc `models.clip` ; `models/model_manager.py:353-377` |
| Modèle des petits profils | OpenCLIP `ViT-L-14`, poids `laion2b_s32b_b82k`, 768 dimensions. Profils `legacy` et `8gb`. | bloc `models.clip_legacy` ; `models/model_manager.py:325-349` |
| Licences déclarées par Facet | SigLIP 2 : Apache-2.0 (code et poids). OpenCLIP ViT-L-14 : MIT (code et poids). Les deux sont admis en mode commercial. | `licensing.py:134-138`, `docs/THIRD_PARTY_MODELS.md:35-36` |
| Mémoire graphique prévue par Facet | 5 Go pour SigLIP 2 SO400M ; le commentaire du code indique environ 4 Go pour l'ancien ViT-L-14. | `models/model_manager.py:1356-1357` (`MODEL_VRAM_REQUIREMENTS`) |
| Image encodée | L'image décodée entière passe par le préprocesseur du modèle. Résultat normalisé L2, converti en `float32`. | `processing/multi_pass.py:1853-1893` |
| Texte encodé | Pour SigLIP : remplissage fixe à 64 jetons (`padding="max_length", max_length=64`). Le code note qu'un remplissage dynamique « collapses similarities to noise ». Résultat normalisé L2. | `models/tagger.py:39-62` |
| Encodeur de requête | Chargé en `float32`, hors du chemin `fp16` de l'analyse. Le code exige une nouvelle mesure du classement avant tout changement de précision. | `api/routers/search.py:346-357` |
| Stockage | Colonne BLOB `photos.clip_embedding`, `float32`, dans la base SQLite principale. | `utils/embedding.py:14-27` |
| Index | Table virtuelle `photos_vec` de `sqlite-vec` (`vec0`, distance cosinus), en plus du BLOB. Dépendance facultative. | `db/vec.py:96-103`, `pyproject.toml:134-136` |
| Repli | Sans `sqlite-vec` : matrice NumPy en mémoire et un produit matrice-vecteur. Le projet annonce « ~440MB for 100k photos ». | `api/routers/search.py:604-638`, `pyproject.toml:135` |
| Filtres | Avec `sqlite-vec`, la requête KNN n'accepte pas de clause `WHERE`. Facet demande quatre fois plus de candidats (1 000 au plus), puis filtre après coup. Une autre voie plafonne à 4 096 voisins puis retombe sur un balayage complet. | `api/routers/search.py:415-466`, `804-827` |
| Seuil | Seuil de cosinus propre à chaque modèle : 5 % pour SigLIP 2, 15 % pour ViT-L-14. La valeur SigLIP vient d'un échantillon de 34 photos. | `docs/CONFIGURATION.md:603` |
| Classement | Mélange fixe : 70 % similarité vectorielle, 30 % recherche plein texte sur légendes et tags. | `api/routers/search.py:970-980`, `docs/VIEWER.md:635` |
| Mélange d'espaces | La dimension stockée décide de l'encodeur de requête. Un index bâti pour une autre dimension est détruit et reconstruit. Les lignes d'une autre dimension sont écartées. | `api/routers/search.py:218-289`, `db/vec.py:83-93`, `utils/embedding.py:67-112` |
| Changement de modèle | Réencodage complet de la bibliothèque (`--force`, `--pass embeddings`, `--recompute-embeddings`). | `docs/COMMANDS.md:325` |
| Actualisation | Un fichier est « à analyser » si son chemin est absent de la base. Un fichier modifié sur place n'est repris que sur demande (`--force`). Le mode veille relance une analyse incrémentale après une période de calme. | `processing/scorer.py:3171-3193`, `facet.py:1962-1987`, `processing/watcher.py:1-8` |
| Invalidation du cache de recherche | Jeton de révision aléatoire, avancé par des déclencheurs SQLite à chaque insertion, suppression ou changement de vecteur. | `db/embedding_revision.py` |
| Suppressions | Commande explicite. Elle s'arrête si toutes les photos semblent manquantes, signe probable d'un volume démonté. | `docs/COMMANDS.md:530-554` |
| RAW et JPEG jumeaux | Un RAW accompagné d'un JPEG de même nom dans le même dossier n'est pas analysé. | `facet.py:1962-1987` |
| Langues de requête | La documentation de Facet ne dit rien de la langue des requêtes. | `docs/VIEWER.md:633-648` |

### 2.3 Mesure publiée par Facet

Facet publie une mesure synthétique de son repli NumPy : 20 000 vecteurs de 1 152 dimensions, cache système chaud, sans inférence. Recherche à chaud entre 1,9 et 3,1 ms. Premier appel entre 80 et 82 ms (`docs/research/numpy-cache-review.md`).

Cette mesure est celle de Facet, sur sa machine, en Python. Elle n'est pas une mesure de MediaHub. Elle indique seulement qu'un balayage exact reste rapide à cette taille.

### 2.4 Ce qui se transpose, ce qui ne se transpose pas

| Idée de Facet | Transposable en Swift ? | Commentaire |
|---|---|---|
| Vecteurs normalisés, produit scalaire exact | Oui | Accelerate fournit le produit matrice-vecteur. |
| Étiqueter chaque vecteur par son espace et refuser tout mélange | Oui | À faire par identifiant explicite plutôt que par dimension : deux modèles peuvent partager une dimension. |
| Remplissage fixe à 64 jetons pour SigLIP | Oui, obligatoire | Règle du modèle, pas de Facet. |
| Seuil propre à chaque modèle | Oui | À étalonner sur notre corpus, pas à recopier. |
| Garde-fou « tout semble manquant » | Déjà présent | La découverte de MediaHub ne réconcilie qu'après un parcours complet. |
| Ne pas analyser le RAW d'un couple | Oui | Rejoint la slice 039. |
| Révision pour invalider la matrice en mémoire | Oui | GRDB sait observer une table. |
| `sqlite-vec` | Pas de gain d'échelle ici | Extension en C, encore « pre-v1 ». Balayage exhaustif dans sa version stable. Ce n'est pas une preuve qu'aucune intégration à GRDB soit impossible. Voir [02](02-modeles-moteurs-index.md), section 4. |
| PyTorch, `transformers`, `open_clip` | Non | Pile Python de plusieurs gigaoctets. Contraire à « léger » et à « simple à distribuer ». |
| SigLIP 2 SO400M | Non pour un premier périmètre | 4,5 Go en `float32` sur Hugging Face. Hors de « léger ». |
| Mélange 70/30 avec le plein texte | Non retenu | MediaHub n'a ni légendes ni tags IA. Mélanger deux scores rend le classement inexplicable. |
| Filtrage après la recherche approchée | À éviter | Perd des résultats quand le filtre est sélectif. Voir [04](04-fonctionnement-et-experience.md), section 7. |

Aucun code de Facet n'a été copié.

## 3. Excire Foto

Sources consultées le 2026-12-08 : fiches « Facts », centre d'aide et manuel de l'éditeur (Pattern Recognition Company GmbH, Lübeck), plus quelques tests de presse cités à part. Les adresses sont en section 5.

### 3.1 Versions

| Produit | Version | Date | Source |
|---|---|---|---|
| Excire Foto 2027 (application autonome, macOS et Windows) | 5.1.1 | sortie en juin 2026, mise à jour 5.1 annoncée le 9 novembre 2026 | [E1], [E2] |
| Excire Search 2026 (module pour Lightroom Classic) | 5.0.6 | septembre 2025 | [E3] |

### 3.2 Ce que l'éditeur annonce

| Fonction | Formulation de l'éditeur | Nature de la source |
|---|---|---|
| Recherche en texte libre | « search for photos by entering any text—regardless of manually assigned keywords » | manuel [E4] |
| Mots-clés automatiques | « The AI recognizes around 650 different contents. » | fiche [E5] |
| Texte visible dans les photos | « visible text in photos is detected automatically » | centre d'aide [E6] |
| Photos semblables, personnes, visages, doublons, esthétique | fonctions distinctes de la recherche en texte libre | manuel, centre d'aide |
| Traitement local | « All analysis functions of Excire Foto and Excire Search run purely locally on the user's computer. No image data is uploaded to the cloud. » | centre d'aide [E7] |

### 3.3 Ce qui est effectivement documenté

| Sujet | Ce que dit l'éditeur | Source |
|---|---|---|
| Langue de la requête | Allemand ou anglais, par un sélecteur à côté du champ : « toggle between German (DE) and English (EN) ». Le français n'est mentionné nulle part. | [E4] |
| Langue de l'interface | Allemand et anglais pour Excire Foto 2027. | [E1] |
| Connexion Internet | « The program requires Internet access once every 30 days to check for a valid license. » | [E8] |
| Configuration | macOS 12 ou plus récent, 8 Go de mémoire au minimum, 16 Go recommandés. Versions Apple Silicon et Intel. | [E8] |
| Base de données | Dans Application Support. « about 900 MB for 100,000 photos ». Le manuel donne ailleurs 250 Mo : les deux chiffres de l'éditeur se contredisent. | [E8], [E9] |
| Aperçus | Environ 25 Go pour 100 000 photos à la qualité maximale. Aperçus de 1 280 × 720. | [E8], [E9] |
| Taille conseillée | « a maximum of 1 million photos in a single Excire Photo database » | [E10] |
| Durée d'analyse | Excire Search : « approximately 10,000 photos are processed per hour » sur « average hardware ». Aucun débit publié pour Excire Foto. | [E11] |
| Interruption | Les données déjà calculées sont conservées. L'analyse se reprend par dossier. | [E12] |
| Dossiers déconnectés | La recherche et l'affichage restent possibles grâce aux aperçus. | [E12] |
| Fichiers modifiés | Pas de surveillance automatique. Une photo modifiée sous le même nom n'est pas réanalysée par la synchronisation. | [E13] |
| Changement de génération d'IA | Les photos doivent être analysées de nouveau pour profiter d'une nouvelle fonction. | [E6] |
| Formats | Longue liste, dont DNG, HEIC et de nombreux RAW. | [E1] |

Tous les chiffres de ce tableau sont ceux de l'éditeur. Ce ne sont pas des mesures.

### 3.4 Ce qui reste inconnu

Aucune source de l'éditeur ne décrit :

- la famille du modèle de recherche en texte libre, ni ses encodeurs ;
- la façon dont l'allemand et l'anglais sont pris en charge ;
- la dimension des vecteurs, ni la nature des « image signatures » ;
- le type d'index et la mesure de distance ;
- le prétraitement et l'image réellement analysée ;
- le moteur d'inférence sur macOS, l'usage du processeur graphique ou du Neural Engine ;
- l'ordre des résultats d'une recherche en texte libre, et l'existence d'un score par photo ;
- le comportement quand rien ne correspond ;
- l'appariement des RAW et des JPEG dans la grille.

Aucune de ces inconnues n'est comblée par déduction dans ce dossier.

### 3.5 Référence d'expérience utilisateur

Ce qu'Excire montre est une référence d'usage. Ce n'est pas une promesse de qualité équivalente : son modèle est inconnu, et il n'accepte pas le français.

| Observation | Source | Ce que l'on peut en retenir |
|---|---|---|
| Deux entrées : un dialogue dédié, et un champ dans la barre de filtres avec un choix « Content », « Text in photos », « Metadata ». | manuel [E9] | Un choix de mode visible, dans le champ. |
| Bascule automatique : un mot seul lance la recherche par mot-clé, une phrase lance la recherche par IA. | centre d'aide [E14] | Non retenu : le mode doit rester explicite. |
| Avertissement : « You cannot search for file names or folder names using this function. » | manuel [E4] | Dire ce que la recherche ne fait pas. |
| Réglage « Distance limit » et nombre maximal de résultats. | manuel [E4] | Une coupe par nombre. Un seuil réglable n'est pas retenu pour un premier périmètre. |
| Périmètre : toute la base, la vue courante, ou des dossiers. | manuel [E4] | Chez nous : la vue courante, toujours. |
| Le résultat s'affine ensuite par les filtres. | manuel [E4], centre d'aide [E14] | Même principe que nos filtres par ET. |
| Icône par dossier : analyse incomplète ou complète. Filtre « Photo not analyzed ». Rapport des fichiers non analysables. | manuel [E15] | Rendre visibles l'avancement et les fichiers non analysés. |
| Barre de progression, détail au clic, annulation. | manuel [E12] | Conforme au principe V. |
| Conseil d'essayer d'abord sur un petit lot. | manuel [E12] | À reprendre dans le panneau d'import du modèle. |
| Un testeur note qu'on ne peut « pas faire grand-chose » pendant l'analyse. | presse [E16], source secondaire | Point à ne pas reproduire : la recherche doit rester utilisable pendant l'analyse. |

## 4. Ce que l'audit apporte à la décision

| Constat | Conséquence |
|---|---|
| L'application n'a aucun droit réseau. | Un modèle importé ou embarqué préserve cette garantie. Un téléchargement intégré la retire. |
| Une seule bibliothèque est en mémoire, et les filtres sont calculés en Swift. | Un classement exact après filtrage est le plus simple et le plus juste. |
| `KeywordIndexer` et `ai_technical` existent. | L'analyse de fond et la provenance ont des modèles à suivre. |
| Aucune empreinte de contenu. | La péremption repose sur la taille et la date. |
| Aucune mesure au-delà de 50 000 photos. | Les estimations à un million restent théoriques. |
| Facet utilise SigLIP 2 et un produit scalaire exact comme repli. | La famille de modèles et la recherche exacte ont un précédent proche. |
| Facet filtre après une recherche approchée. | Défaut à ne pas reproduire. |
| Excire limite la requête à l'allemand et à l'anglais. | Le français natif serait un apport réel, à prouver sur corpus. |

## 5. Sources

Toutes consultées le 2026-12-08.

| Repère | Adresse |
|---|---|
| Facet, code | `https://github.com/ncoevoet/facet`, commit `9925208059cf9e65be76846a2088404fa83c3057` |
| [E1] | `https://excire.com/en/facts/excire-foto-2027/` |
| [E2] | `https://excire.com/en/excire-foto-2027-video-search-reverse-geocoding-update/` |
| [E3] | `https://excire.com/en/facts/excire-search-2026/` |
| [E4] | `https://learning-center.excire.com/s/excire-foto/m/excire-foto-2027-quickstart-en/a/free-text-search-with-x-prompt-ai` |
| [E5] | `https://excire.com/en/facts/excire/` |
| [E6] | `https://support.excire.com/portal/en/kb/articles/excire-foto-version-comparison` |
| [E7] | `https://support.excire.com/portal/en/kb/articles/does-excire-upload-data-to-the-cloud` |
| [E8] | `https://support.excire.com/portal/en/kb/articles/what-are-the-necessary-hardware-system-requirements` |
| [E9] | Manuel Excire Foto 2027 Quickstart, export HTML officiel : `https://excire.com/manuals/Excire-Foto-2027-Quickstart-(EN).zip` |
| [E10] | `https://support.excire.com/portal/en/kb/articles/how-many-photos-can-excire-foto-manage` |
| [E11] | `https://support.excire.com/portal/en/kb/articles/why-is-the-initialization-of-photos-slow` |
| [E12] | `https://learning-center.excire.com/s/excire-foto/m/excire-foto-2027-quickstart-en/a/adding-photos-in-excire-foto` |
| [E13] | `https://support.excire.com/portal/en/kb/articles/how-to-update-edited-photos-in-excire-foto` |
| [E14] | `https://support.excire.com/portal/en/kb/articles/how-does-the-text-filter-work-in-excire-foto-2027` |
| [E15] | `https://learning-center.excire.com/s/excire-foto/m/excire-foto-2027-quickstart-en/a/folder-status-icons` |
| [E16] | `https://www.ephotozine.com/article/excire-foto-2027-review-37575` (source secondaire) |

Sources non consultables : les tutoriels vidéo de l'éditeur, qui montrent probablement l'ordre des résultats ; les brevets éventuels ; le manuel PDF complet (65 Mo, non ouvert, la version en ligne a été lue).
