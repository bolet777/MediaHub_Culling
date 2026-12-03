# Recherche : lecture technique de quelques photos

**Date** : 2026-12-02, mise à jour le même jour.

## Voie retenue pour cette slice : réimplémentation Swift

La voie Python de l'annexe ci-dessous **n'est pas retenue** pour la slice actuelle. Son bilan et son blocage sandbox restent dans [experiment-report.md](experiment-report.md). Cet abandon ne décide pas de l'architecture d'une future intégration IA de Facet.

**Décision** : les indicateurs sont calculés dans le processus sandboxé, en Swift, sans Python, sans roue, sans modèle, sans exception de sandbox et sans lecture de l'installation Facet. C'est une **réimplémentation**. Elle a ses propres identifiants. Elle n'exécute pas le moteur Facet et ne recopie pas son code. Le dépôt Facet reste MIT (Copyright (c) 2026 Nicolas Coevoet) : aucune ligne n'en est copiée, donc ce texte n'est pas une republication du logiciel Facet.

| Identifiant | Valeur |
|---|---|
| `formula_id` | `culling-swift/laplacian-interior-4/mean-shadow29-highlight225` |
| `parameter_id` | `srgb8-white-matte-exif-long-edge-1600-area` pour des pixels déjà en mémoire, et pour un fichier dont la taille orientée est déjà au plus 1 600 |
| `parameter_id` réduit | `srgb8-white-matte-exif-long-edge-1600-imageio` quand ImageIO a réduit le fichier. Le gris, le laplacien et les seuils 29 / 225 ne changent pas. Les deux identifiants ne se comparent pas. |

Un fichier JPEG ou PNG n'est pas décodé en entier. ImageIO produit l'aperçu orienté, grand côté 1 600 au plus, sans agrandissement. Au-delà de 100 millions de pixels pondérés, le plafond déjà utilisé par la vue agrandie, rien n'est décodé. Le plafond d'essai de 8 millions ne sert plus à refuser une photo de 24 ou 48 Mpx.

### Ce qui a été lu chez Facet, et ce qui est retenu

Lecture seule de `analyzers/technical.py`, `analyzers/image_cache.py` et `utils/histogram.py` au commit `2dadc489713887c56cd899c6db27dfa8c824013a`.

Facet, pour la netteté, convertit le BGR en gris par OpenCV, applique un laplacien 3×3 en `CV_16S`, puis la variance de population (`écart-type²` de `meanStdDev`). L'affichage Facet est `min(10, variance / 50)`. Le noyau par défaut d'OpenCV (`ksize` 1) est :

```text
0  1  0
1 -4  1
0  1  0
```

Les bords suivent `BORDER_REFLECT_101` : OpenCV invente des pixels au cadre. Le gris OpenCV est `0,299 R + 0,587 G + 0,114 B`, avec son propre arrondi entier.

Facet, pour l'exposition de `get_histogram_data`, part d'un histogramme 256 bins et produit une note déjà ramenée à 0–10 : pénalité de luminance `abs(moyenne − 0,5) × 8`, bonus d'étalement, pénalité de kurtosis SciPy, pénalité d'amas (bins 0–29 × 4 et bins 225–255 × 5), départ à 7. `get_exposure_score` est une autre formule et n'est pas cette note.

**Retenu pour cette première expérience**, parce que c'est lisible sans imiter OpenCV ni SciPy :

- **Netteté** : variance de population du laplacien 4-voisins, sur les pixels intérieurs seulement. Pas de division par 50, pas de plafond à 10.
- **Exposition** : luminance moyenne, proportion de tons `≤ 29`, proportion de tons `≥ 225`. Pas de kurtosis, pas de bonus, pas de note sur 10.

Une valeur basse n'est pas un défaut. Texture, bruit, éclairage et intention artistique changent ces nombres. Aucun ne conserve ni ne rejette une photo.

### Définitions exactes

**Ordre** : pixels stockés → composite sur blanc en sRGB 8 bits → réarrangement EXIF → réduction si le grand côté dépasse 1 600 → gris → mesures. Une image plus petite n'est pas agrandie.

**Composite et profil** : dessin dans un bitmap sRGB 8 bits, fond blanc opaque. Une image sans profil est prise telle que le décodeur la fournit dans cet espace. Un profil incorporé est converti vers sRGB par ImageIO et CoreGraphics. La transparence est composée sur le blanc : un pixel entièrement transparent devient blanc. Facet, via Pillow puis OpenCV, n'applique pas ce passage sRGB et ne compose pas sur blanc. Les fichiers avec profil ou avec alpha ne se comparent pas numériquement à Facet.

**Orientation** : étiquette EXIF 1 à 8, réarrangement des pixels sans interpolation. 5 à 8 échangent largeur et hauteur. L'étiquette et le fait que le réarrangement a eu lieu sont rapportés. Le résultat suit la spécification EXIF, pas un appel à Pillow.

**Réduction** : si `max(largeur, hauteur) > 1600`, le grand côté devient 1 600 et l'autre côté est l'entier le plus proche de la proportion, au moins 1. Chaque pixel d'arrivée est la moyenne pondérée par la surface des pixels source qu'il couvre, arrondie à l'entier le plus proche (moitié vers l'extérieur pour les positifs). Ce n'est pas `cv2.INTER_AREA`.

**Gris**, après réduction :

```text
Y = (77 × R + 150 × G + 29 × B + 128) >> 8
```

Les poids somment à 256. Noir, blanc et le gris 128 restent 0, 255 et 128. Ce n'est pas le gris OpenCV.

**Laplacien**, pour un pixel intérieur `(x, y)` :

```text
L = Y(x, y−1) + Y(x−1, y) + Y(x+1, y) + Y(x, y+1) − 4 × Y(x, y)
```

Le cadre d'un pixel est exclu : aucun pixel n'est inventé. S'il n'y a aucun intérieur (largeur ou hauteur inférieure à 3), la variance est absente. Sinon, sur les `N` intérieurs :

```text
variance = (Σ L²) / N − ((Σ L) / N)²
```

**Exposition**, sur tous les pixels de l'image analysée, cadre compris :

```text
luminance_moyenne = (Σ Y) / (N × 255)          # 0 à 1
proportion_sombre = nombre de Y ≤ 29 / N
proportion_claire = nombre de Y ≥ 225 / N
```

Les seuils 29 et 225 sont les mêmes bins que l'amas d'ombres et de hautes lumières lu dans Facet. Ici ce sont des proportions, pas une pénalité.

### Ce qui empêche une comparaison numérique directe avec Facet

Le gris, les bords du laplacien, l'absence de plafond `/ 50`, l'absence de la note d'exposition, le filtre de réduction, le passage sRGB et le fond blanc. Même une image synthétique sans profil ne doit pas être présentée comme égale à `tech_sharpness` ou à `exposure_score`.

## Annexe : étude Python du 2026-12-02, non retenue

**Lecture seule** du dépôt Facet, faite avant la sonde. Aucune installation pendant cette lecture. Le dépôt Facet n'a pas été modifié. La sonde qui a suivi est dans [experiment-report.md](experiment-report.md) : aucun Python `>= 3.10` n'est visible depuis la copie sandboxée. Cette annexe explique ce qui avait été envisagé. Elle n'est pas la voie de la slice.

## 1. Version épinglée

| Champ | Valeur lue le 2026-12-02 |
|---|---|
| Dépôt | `/Users/cyril/Documents/2-DEV/facet` (fork, non modifié) |
| Commit | `2dadc489713887c56cd899c6db27dfa8c824013a` |
| `git describe` | `v1.31.0-110-g2dadc489` |
| `pyproject.toml` `version` | `1.31.0` |
| Date du commit | 2026-12-01 12:15:24 −0500 |
| Arbre de travail | propre à cette lecture |

**Décision** : épingler le **commit** `2dadc489713887c56cd899c6db27dfa8c824013a`, pas l'étiquette `v1.31.0`. L'étiquette est 110 commits plus ancienne. Le numéro `1.31.0` du fichier de projet n'a pas bougé ; il ne désigne pas à lui seul ce code.

**Rationale** : la constitution laisse ouverte la révision à épingler. Cette lecture la fixe pour cette slice seulement.

**Alternatives** : l'étiquette `v1.31.0` (code plus ancien) ; la branche mobile du fork (elle bougerait sous les pieds de Culling).

## 2. Réutiliser le code, ne pas le réécrire

**Décision** : un adaptateur de Culling **appelle** deux fonctions du commit épinglé. Il ne les recopie pas. Il ne modifie pas le fork. Il ne lance pas la commande de balayage de Facet.

Fonctions réutilisées, telles qu'elles sont dans ce commit :

| Fonction | Fichier | Rôle pour cette slice |
|---|---|---|
| `TechnicalAnalyzer.get_sharpness_data(image, cache=None)` | `analyzers/technical.py` | netteté : variance du laplacien, puis valeur ramenée à 10 |
| `TechnicalAnalyzer.get_histogram_data(image, shadow_threshold=0.15, highlight_threshold=0.10, cache=None)` | `analyzers/technical.py` | exposition : la clé `exposure_score` de ce dictionnaire |
| `laplacian_variance` | `analyzers/image_cache.py` | appelée par `get_sharpness_data` |
| `gray_histogram` | `analyzers/image_cache.py` | appelée par `get_histogram_data` |

Fonctions **du même fichier** qui ne sont **pas** la lecture retenue :

| Fonction | Pourquoi elle n'est pas utilisée |
|---|---|
| `get_exposure_score` | autre formule (part des pixels presque noirs ou presque blancs, départ à 10). Ce n'est pas la valeur que Facet enregistre dans `exposure_score`. |
| `get_iso_adjusted_sharpness` | compensation selon l'ISO. Le balayage qui remplit `tech_sharpness` ne l'applique pas : il arrondit `get_sharpness_data` [`normalized`]. |
| `get_color_harmony_data`, `get_noise_estimate`, `get_contrast_score`, `get_dynamic_range` | autres indicateurs. Le périmètre validé n'en demande aucun. |
| `score_photo_from_pil` (`processing/scorer.py`) | enchaîne esthétique, visages, composition, note globale. Hors périmètre, et elle charge des modèles. |

`exposure_score` enregistré par Facet pendant un balayage complet peut encore être **recalculé** plus tard, quand un drapeau de silhouette existe (`update_all_aggregates`). Cette slice n'appelle pas ce second passage : elle n'a pas de détection de visage. L'indicateur d'exposition est donc celui de `get_histogram_data` au moment de l'appel, avec les seuils par défaut `0.15` et `0.10` (les mêmes que 15 % et 10 % dans la configuration de Facet).

**Rationale** : ces deux fonctions sont le plus petit code qui produit déjà la paire validée. Les recopier figerait une copie que le commit épinglé ne corrigerait plus. Lancer le balayage entier ramènerait les modèles et la note globale.

**Alternative écartée** : réécrire le laplacien et l'histogramme dans Culling. Ce serait une autre définition, à justifier par une mesure, pas une réutilisation. Le point de décision de l'expérimentation peut y mener si l'import du commit épinglé s'avère disproportionné. Il n'est pas le choix de départ.

## 3. Dépendances réellement nécessaires

Les trois fichiers (`technical.py`, `image_cache.py`, `utils/histogram.py`) importent au chargement **NumPy** et **OpenCV** (`cv2`). `get_histogram_data` importe **SciPy** au moment du calcul (`scipy.stats.kurtosis`) pour le terme de bimodalité. Si SciPy manque, ce terme vaut 0 et **l'indicateur d'exposition change**. SciPy fait donc partie de la définition retenue, pas d'un extra.

Le décodage de l'image n'est pas dans ces trois fichiers. `utils/image_loading.py` (`load_image_from_path`, `open_nonraw_image`) entraîne Pillow, pillow-heif, rawpy, et le reste du chargeur RAW. L'adaptateur **ne l'importe pas**. Il décode lui-même les JPEG et les PNG avec Pillow (`ImageOps.exif_transpose`), puis construit le tableau BGR par la même conversion que `pil_to_bgr` : RGB vers BGR. Cette conversion est une ligne de frontière, pas une copie de l'analyseur.

Roues prévues pour l'environnement privé, et rien d'autre :

| Roue | Plancher repris de Facet | Rôle |
|---|---|---|
| `numpy` | `>=1.24` | histogrammes et tableaux |
| `opencv-python-headless` | `>=4.8` | `cv2` sans interface. Facet déclare `opencv-python` ; les appels utilisés (`cvtColor`, `Laplacian`, `calcHist`, `meanStdDev`, `resize`) n'ont pas besoin de l'interface. L'expérimentation vérifie que la roue headless les fournit. |
| `scipy` | `>=1.10` | kurtosis de l'indicateur d'exposition |
| `pillow` | `>=11.3` | ouverture JPEG/PNG et redressement EXIF |

**Ne font pas partie de cet appel** : torch, torchvision, open-clip, pyiqa, insightface, mediapipe, rawpy, tifffile, imagecodecs, hdbscan, ni aucun poids.

### Pourquoi un import ordinaire n'est pas « léger »

`analyzers/__init__.py` importe `FaceAnalyzer`. `analyzers/face.py` importe `analyzers/face_blendshapes.py`, qui importe `models.weights` dès le chargement du fichier. Donc `from analyzers.technical import TechnicalAnalyzer` charge la chaîne des visages **avant** de calculer une netteté.

**Décision** : l'adaptateur charge les trois fichiers par leur chemin, après avoir placé des modules vides dans le cache d'import pour que `analyzers` et `utils` ne exécutent pas leur `__init__.py`. L'expérimentation doit montrer que `torch`, `insightface` et `mediapipe` sont absents des modules chargés. Si ce chargement échoue ou tire une dépendance lourde, on s'arrête au point de décision. On ne modifie pas le fork pour le rendre importable autrement.

## 4. Sans poids de modèle, ce n'est pas sans dépendance lourde

| | Cette lecture | Un balayage Facet |
|---|---|---|
| Poids de modèle | aucun : pas de fichier téléchargé depuis un dépôt de modèles | esthétique, visages, embeddings |
| Code exécuté | deux fonctions d'analyse technique | notation, visages, séries, note globale |
| Dépendances binaires | OpenCV, NumPy, SciPy, Pillow | les mêmes, plus PyTorch et le reste du projet |
| Taille | OpenCV headless est volumineux (roue binaire), sans être un modèle | l'environnement complet et les poids le sont bien davantage |
| Ce que « sans modèle » ne promet pas | un processus Python instantané, ni une installation de quelques kilo-octets | — |

Le coût à juger au point de décision est celui de **l'environnement privé** (interpréteur déjà présent, quatre roues, chargement d'OpenCV) et du **décodage de douze images**, pas celui d'un modèle.

## 5. Taille d'image, orientation, limites des indicateurs

### Ce que fait Facet

`load_image_from_path` décode l'image entière. Pour un RAW, c'est le dématriçage « metrics » (exposition fidèle, sans auto-luminosité par image), pas l'aperçu embarqué. Le commentaire de `utils/histogram.py` le dit : l'aperçu a une courbe de tons cuite, acceptable pour l'affichage, trompeur pour mesurer l'exposition. Aucun rétrécissement n'a lieu avant `get_sharpness_data` ni `get_histogram_data`. L'orientation EXIF est appliquée par `ImageOps.exif_transpose` dans `open_nonraw_image`.

La variance du laplacien **dépend de la taille**. Deux photos de mégapixels différents n'ont pas des nettetés comparables, même dans une bibliothèque Facet. Ramener la variance à un maximum de 10 (`variance / 50`) ne retire pas cet effet.

### Décision pour Culling

Analyser le cadre entier reproduirait la définition Facet et rendrait douze RAW disproportionnés (`rawpy`, mémoire). Analyser l'aperçu déjà en cache de Culling mélangerait un autre décodeur.

**Paramètre retenu** : après redressement EXIF, si le grand côté dépasse **1 600 px**, le réduire à 1 600 px avec `cv2.INTER_AREA`. Ne pas agrandir une image plus petite. Enregistrer la taille source et la taille analysée.

1 600 px est le grand côté déjà utilisé pour l'aperçu de Culling. Le fixer rend les douze indicateurs **comparables entre eux**. Ils ne sont **pas** la colonne `tech_sharpness` d'un balayage Facet plein cadre. L'expérimentation mesure l'écart entre le plein cadre et 1 600 px sur des images synthétiques, avant toute interface. Si cet écart rend l'indicateur inutile, ou si le plein cadre de douze JPEG est en fait bon marché **et** qu'on accepte de ne comparer que des photos de même taille, le point de décision peut changer le paramètre. Il ne le change pas en silence : un autre grand côté est une autre condition de calcul.

**Orientation** : `ImageOps.exif_transpose` avant la mesure. La valeur EXIF lue (1 à 8), et le fait que le redressement a eu lieu, sont enregistrés. Une rotation à angle droit des mêmes pixels ne change presque pas un histogramme ni un laplacien symétrique ; le redressement fixe tout de même la taille enregistrée sur l'image droite. Les JPEG et PNG de l'expérimentation passent par là.

**Formats de cette slice** : JPEG et PNG seulement. HEIC demanderait pillow-heif, et Facet documente un double redressement selon la version de cette roue. RAW demanderait rawpy et un dématriçage complet, qui est une autre définition de pixels que le JPEG. Les deux restent `unsupported`, photo par photo, sans faire échouer les autres. Ajouter une roue pour eux serait un autre accord, pas le repli de cette slice.

**Netteté affichée** : `min(10, variance / 50)`, arrondie à deux décimales comme le balayage Facet le fait en écrivant `tech_sharpness`. La variance brute est conservée à côté. L'ISO n'entre pas dans le calcul. Une valeur basse signifie peu de contours **à cette taille** : flou, sujet lisse, brume, ou flou choisi. Ce n'est pas un défaut déclaré.

**Exposition affichée** : la valeur déjà arrondie à deux décimales par `get_histogram_data`. La formule, dans ce commit, est :

- luminance moyenne `mean` entre 0 et 1 ;
- pénalité de luminance `abs(mean - 0.5) * 8` ;
- bonus d'étalement `min(4, écart-type / 20)` ;
- pénalité de bimodalité `max(0, kurtosis_signée - 1) * 0.6`, kurtosis de Fisher sur l'histogramme, ou 0 si SciPy manque (SciPy est exigé ici pour ne pas prendre cette branche) ;
- pénalité d'amas : part des tons dans les bins 0–29, fois 4, plus part des tons dans les bins 225–255, fois 5 ;
- résultat `clamp(7 - pénalité de luminance + bonus − pénalité de bimodalité − pénalité d'amas, 0, 10)`.

Une image de nuit ou un sujet sombre volontaire a une luminance moyenne basse et beaucoup de tons dans les bins sombres : l'indicateur baisse **sans que la photo soit ratée**. Les drapeaux « amas d'ombres » et « amas de hautes lumières » (seuils 0,15 et 0,10) et la luminance moyenne servent à **expliquer** le nombre. Ils ne sont pas des indicateurs supplémentaires, et ils ne deviennent pas un texte « sous-exposée » ou « surexposée ».

`get_exposure_score` n'est pas cet indicateur. Les deux nombres ne se comparent pas.

## 6. Environnement privé et processus

**Décision** : environnement créé seulement après accord, au moment de l'expérimentation, jamais pendant cette préparation.

- Dossier privé de Culling, sous son Application Support (conteneur sandboxé le moment venu). Pas `~/Library/Application Support/Facet`. Pas `/Applications/Facet.app`. Pas le site-packages de l'utilisateur.
- Interpréteur **déjà installé**, Python `>= 3.10` (plancher de Facet). Aucun interpréteur n'est téléchargé. S'il n'y en a pas, l'expérimentation s'arrête et le dit.
- `venv` dans ce dossier privé. Variables : `PYTHONNOUSERSITE=1`, `PYTHONDONTWRITEBYTECODE=1`. Aucun `HF_HOME`, `TORCH_HOME` ni `FACET_MODELS_DIR` pointant vers le Facet personnel.
- Le code épinglé est obtenu par `git archive` du commit, écrit **dans le dossier privé**. Cette commande lit le dépôt et n'y écrit pas. Elle n'est pas lancée pendant la préparation.
- Le processus de l'application, plus tard : l'exécutable est le Python du `venv` ; l'argument est l'adaptateur `Engine/technical_reader.py` ; le répertoire de travail est un dossier de tâche privé, pas le dossier des photos ; l'entrée est un fichier de tâche ; la sortie standard porte les événements ; rien n'est écrit à côté des photos.

## 7. Progression, annulation, erreurs, résultats périmés

Ce n'est pas le protocole `@FACET_PROGRESS` du balayage complet. L'adaptateur émet le contrat de `contracts/lecture-technique.md`, parce qu'il ne passe pas par la commande `facet`.

- **Progression** : un événement après chaque photo, `current` sur `total`, avec l'identifiant de la photo qui vient d'être traitée.
- **Annulation** : drapeau regardé **avant** chaque photo. La photo en cours n'est pas enregistrée si l'annulation arrive pendant son calcul, et elle ne reçoit pas de code d'erreur (`cancelled_incomplete` n'existe pas). Aucun événement `result` après l'événement `done` d'annulation. Fermer l'application termine le processus. Si le processus se termine sans événement `done`, la demande est `failed` : les lignes déjà écrites restent, aucune ligne nouvelle n'est ajoutée.
- **Erreur par photo** : une photo illisible, disparue, ou d'un format hors périmètre (RAW, et tout format que l'expérimentation n'a pas admis) produit un `error` et la demande continue.
- **Périmé** : un résultat est jeté s'il porte un autre `job_id` que la demande en cours, une autre bibliothèque, une photo absente de la liste figée au lancement, ou une empreinte (taille, date de modification, chemin relatif) différente de la photo au moment de l'enregistrement. Une demande annulée n'accepte plus rien.

## 8. Provenance, paramètres, version des calculs

Chaque ligne conservée porte :

- le nom `facet`, la version de fichier `1.31.0`, le commit complet ;
- `formula_id` = `facet-2dadc489/sharpness-laplacian-div50-cap10/exposure-histogram-v1` ;
- `parameter_id` = `long-edge-1600-inter-area-exif-transpose-scipy-kurtosis` ;
- les tailles source et analysée, l'étiquette d'orientation, le fait que le redressement a eu lieu ;
- l'instant, l'identifiant de demande, l'empreinte du fichier lu.

Deux `parameter_id` ou deux `formula_id` différents : l'interface les montre, et elle dit qu'ils ne se comparent pas. Une nouvelle lecture **réussie** de la même photo remplace la ligne. Une lecture échouée remplace la ligne par l'échec, sans inventer les nombres précédents : l'échec est l'état actuel. Les décisions ne sont pas dans cette ligne.

## 9. Point de décision

L'expérimentation isolée (tâche dédiée, **après accord**, jamais pendant cette préparation) répond à quatre questions, sur des images synthétiques temporaires :

1. Les quatre roues suffisent-elles, et le chargement par chemin évite-t-il torch, insightface et mediapipe ?
2. Sur des images synthétiques connues (dégradé, cadre uni, contours dessinés), quelles valeurs les deux fonctions renvoient-elles réellement, et quel est l'écart plein cadre / 1 600 px ? Le relevé n'ajoute pas de plafond. Si une fonction plafonne déjà, le rapport le dit à part de la valeur brute.
3. Le dossier d'images et le dépôt Facet sont-ils inchangés (empreinte avant / après) ?
4. Quels sont le temps à froid, le temps à chaud et la taille du `venv` pour douze images ? Aucun seuil « acceptable » n'est convenu. Le rapport donne les chiffres et ne les convertit pas en feu vert.

On présente les chiffres et on s'arrête. L'interface et la migration attendent une décision explicite. Réécrire les formules, élargir les roues, ou abandonner la réutilisation sont des suites possibles ; aucune n'est décidée par le rapport.

**Alternatives si le coût est disproportionné** : laisser la slice non intégrée ; ou, seulement après un autre accord, réécrire les deux formules en Swift sur un bitmap ImageIO. Ce serait une réimplémentation, avec ses propres `formula_id`, pas une réutilisation de Facet.
