# Mesures du cache de vignettes, avant implémentation

**Date** : 2026-12-06. **Statut** : mesures faites sur un harnais jetable. Aucun code de production modifié. Aucune tâche d’implémentation commencée.

## 1. Commits

| Dépôt | Commit | Rôle |
|---|---|---|
| MediaHub_Culling | `a5b313444a0a9dd8ccd701dd277f7ffedf53c276` — « feat: écrire la note Exif du HEIC principal (slice 030) », 2026-12-06 03:43 -0500 | Code mesuré. Arbre de travail propre au moment de la mesure. |
| digiKam | `a0f2ef62cf13533e6c1d98946f39d242617ec1b1` — « enable KIO for Immich plugin », 2026-12-06 | Cité par l’audit. **Pas** le code mesuré. Ses seuils (6 % de la RAM, 100 à 1 024 Mo pour les images entières) ne sont pas repris. |

## 2. Constats relus dans le code

Fichier `Sources/CullingMedia/ThumbnailLoader.swift`, au commit ci-dessus.

| Constat de l’audit | Dans le code |
|---|---|
| Plafond mémoire de 800 entrées, sans budget en octets | `memory.countLimit = 800`. Aucun plafond de coût. |
| Dossier disque sans purge | `defaultCacheDirectory()` vise `Caches/MediaHubCulling/thumbnails`. `writeToDisk` ajoute un JPEG et ne retire rien. |
| Variante identifiée par bibliothèque, chemin, taille, date et côté demandé | `ThumbnailRequest.cacheKey` assemble ces cinq valeurs, puis en fait une empreinte. |

Relecture au début de l’implémentation (T001), `HEAD` `a5b313444a0a9dd8ccd701dd277f7ffedf53c276`. `git diff` de ce commit sur `ThumbnailLoader.swift` est vide. `countLimit`, `cacheKey` et `writeToDisk` n’ont pas bougé depuis la mesure. Aucun de ces trois points n’est modifié par cette relecture.

Le chargement annule la demande précédente de la cellule (`PhotoItem.cancelLoading`) et ignore un résultat trop ancien (`PreviewController.publish`, `ViewerController.publishFull`). Cette slice ne change pas ces règles.

## 3. Conditions

| Condition | Valeur |
|---|---|
| Machine | Mac17,8, Apple M5 Pro, 18 cœurs, 64 Gio (`68719476736` octets) |
| Système | macOS 26.7.3, build `25G342` |
| Alimentation | non relevée |
| Build du harnais | `swiftc -O`, sources compilées telles quelles : `ThumbnailLoader.swift`, `ImageDecoder.swift`, `WorkScheduler.swift` |
| Lieu | dossier créé dans le répertoire temporaire du système, supprimé à la fin du processus. Pas `~/Library/Caches`, pas de photothèque, pas de catalogue. |
| Passes | une campagne, pas cinq répétitions statistiques. Les temps sont ceux de cette exécution. |
| Limite | images synthétiques. Le JPEG de couleur unie sous-estime la taille disque. Un second échantillon bruité est plus lourd que ces aplats. Ce n’est pas un plafond garanti, et ce n’est pas une photo réelle. |

Le harnais reste dans `/tmp/mh-thumb-measure`. Il n’est pas ajouté au dépôt.

## 4. Ce qui est mesuré et ce qui est estimé

| Grandeur | Nature |
|---|---|
| Octets du tampon décodé (`bytesPerRow × height`) | **mesure** sur l’image produite par le décodeur actuel |
| `largeur × hauteur × 4` | **estimation**. Elle a coïncidé avec le tampon pour toutes les images 8 bits de cette campagne. |
| Mémoire résidente du processus | **mesure** (`task_info`, `resident_size`), pour un seul chargeur quand c’est dit |
| Nombre et octets des fichiers du dossier de cache | **mesure** |
| Temps de `load` | **mesure** d’un appel, décodage et écriture compris lorsqu’il s’agit d’un premier passage |
| Lecture mémoire synchrone | **mesure** de l’accès déjà en mémoire, hors appel asynchrone |

La résidence du processus à la fin de la première campagne (**987 Mo**) n’est **pas** le coût d’un cache : plusieurs chargeurs restaient vivants. Seul le delta du premier chargeur est retenu comme mesure de processus.

## 5. Campagne A — 1 000 images de couleur unie

Formes : 400 paysages 1600×1200, 250 portraits 1200×1600, 150 panoramas 2000×640, 100 carrés 1400×1400, 60 petites 700×500, 40 images 1600×1200 avec la balise d’orientation 6. Côté demandé : 512, puis des variantes.

Décodé, une image paysage :

| Côté demandé | Image obtenue | Tampon mesuré | Estimation `l × h × 4` |
|---|---|---|---|
| 256 | 256×192 | 196 608 | 196 608 |
| 512 | 512×384 | 786 432 | 786 432 |
| 1024 | 1024×768 | 3 145 728 | 3 145 728 |

L’orientation 6 au côté 512 donne 384×512 : la balise est appliquée.

| Passe | Résultat |
|---|---|
| Génération des 1 000 sources | 3,6 s |
| Premier `load` (décodage et écriture), n = 1 000 | médiane 3,37 ms, p95 3,99 ms, max 20,26 ms |
| Vignettes encore en mémoire | **800 / 1 000** |
| Octets décodés de ces 800 | **558,4 Mio** |
| Résidence avant / après ce chargeur | 22,8 Mio / 616,1 Mio, delta **593,3 Mio** |
| Fichiers disque | **1 000 JPEG, 5,6 Mio**, aucun autre fichier |
| Second chargeur, mémoire vide, lecture du disque | médiane 0,53 ms, p95 0,67 ms, max 3,43 ms |
| Troisième passe, même chargeur | médiane 0,53 ms, p95 0,64 ms, max 0,78 ms |
| Variante côté 256, 200 images | médiane 1,56 ms ; disque 1 280 JPEG, 7,5 Mio |
| Variante côté 1024, 80 images | médiane 13,63 ms |
| 80 sources réécrites (nouvelle taille et nouvelle date) | médiane 3,21 ms ; disque **1 360 JPEG, 8,0 Mio** |
| Fichier de cache remplacé par du texte | rechargé, le fichier redevient un JPEG, 3,87 ms |

Les 200 vignettes absentes de la mémoire sont les premières du parcours : le plafond de 800 entrées a tenu sur cette exécution. Les anciennes variantes sont restées sur le disque.

La médiane de la deuxième et de la troisième passe est la même, parce que l’appel asynchrone domine. Le maximum distingue la lecture disque (3,43 ms) de la relecture mémoire (0,78 ms). La taille disque de cette campagne n’est pas utilisable comme budget : ces JPEG sont presque unis.

## 6. Campagne B — 24 images bruitées, côté 512

Sources 1600×1200, qualité 0,85, bruit. Moyenne d’un original : 2 188 811 octets. Ce bruit se comprime mal. Sur cet échantillon, les fichiers vont de 119 735 à 120 194 octets. C’est un échantillon haut, pas un plafond garanti pour des photos réelles, et pas une photo type.

| Grandeur | Valeur |
|---|---|
| Génération | médiane 15,92 ms, min 15,37 ms, max 17,54 ms |
| Fichier de vignette | n = 24, total 2 879 512 octets, min 119 735, **médiane 120 014**, max 120 194 |
| Tampon décodé | 512×384, 786 432 octets, les 24 retenues, 18 874 368 octets |
| Résidence du processus, delta | 41 254 912 octets, environ 2,2 fois les tampons |
| 24 000 lectures mémoire synchrones | 0,389 s, **0,016 ms** par lecture |
| Relecture disque, chargeur à mémoire vide | médiane 1,14 ms, min 1,08 ms, max 1,42 ms |

Relire une vignette bruitée depuis le disque est environ quatorze fois plus court que la régénérer (1,14 ms contre 15,92 ms). Une lecture déjà en mémoire est d’un autre ordre (0,016 ms).

## 7. Budgets proposés

Ces nombres deviennent les exigences de [spec.md](spec.md). Ils ne viennent pas de digiKam.

| Budget | Valeur | Justification |
|---|---|---|
| Mémoire des vignettes décodées | **256 Mio** | Le cache plein mesuré pèse 558,4 Mio pour 800 images, et 593 Mio de résidence en plus. 256 Mio en contiennent environ 341 de la forme 512×384 (786 432 octets). C’est plusieurs écrans de grille. Une vignette chassée de la mémoire se relit en 1,14 ms dans l’échantillon bruité, contre 15,92 ms pour la refaire. |
| Une entrée trop grande pour la mémoire | **8 Mio** décodés | Au-dessus de la plus grande image mesurée (1024×768, 3,1 Mio), en dessous du budget entier. Une vignette de côté 512 ou 1024 de cette campagne entre encore. Une entrée au-dessus n’est pas conservée. |
| Disque | **1 Gio** | Si les fichiers pesaient comme la médiane bruitée de 120 014 octets, 1 Gio en contiendrait environ 8 900. Cette médiane n’est pas un maximum garanti. Les fichiers unis, eux, n’occupaient que 5,6 Kio. Le disque mesuré ne fait que croître (1 000, puis 1 280, puis 1 360 fichiers). |
| Un fichier de vignette trop gros | **2 Mio** | Environ dix-sept fois la médiane bruitée. Au-delà, le fichier n’est pas conservé. |
| Dépassement temporaire pendant les écritures déjà lancées | **16 Mio** | Le chargeur décode quatre images à la fois. Quatre fichiers au plafond de 2 Mio font 8 Mio. 16 Mio couvre cet écart sans bloquer la grille. Le nettoyage ramène ensuite le dossier au plafond. |

128 Mio de mémoire et 512 Mio de disque n’ont pas été mesurés dans une campagne comparable. Ce ne sont pas des budgets écartés après comparaison complète : ce sont des alternatives non essayées. Un calcul rapide, sans mesure, dirait qu’environ 170 vignettes 512×384 tiendraient dans 128 Mio, et environ 4 500 fichiers à la médiane bruitée dans 512 Mio. 256 Mio et 1 Gio sont les valeurs initiales acceptées. Pas de nouveau panneau pour les changer.

## 8. Seuils d’acceptation pour la comparaison d’après

Même machine ou une machine dite, même harnais, données temporaires. Une médiane seule ne se compare pas d’une machine à l’autre.

| Critère | Seuil | Base mesurée |
|---|---|---|
| Mémoire décodée après 1 000 chargements au côté 512, un seul chargeur | ≤ 256 Mio | 558,4 Mio |
| Disque après cinq passages sur les **mêmes** clés | ne grandit plus au-delà du plafond, et pas de plus de 1 Mio entre la fin du premier passage et la fin du cinquième | croissance seulement quand la clé change |
| Disque après variantes de côté et sources modifiées | ≤ 1 Gio | 8,0 Mio de fichiers unis, non bornés |
| Relecture disque, échantillon bruité, médiane | ≤ 5 ms | 1,14 ms |
| Génération bruitée, médiane | ≤ 32 ms, soit le double de la base | 15,92 ms |
| Lecture déjà en mémoire, hors appel asynchrone | ≤ 0,05 ms | 0,016 ms |

Le nettoyage ne s’ajoute pas au chemin d’une vignette déjà prête : ces plafonds de temps le disent. Le parcours complet du dossier n’a pas été chronométré, parce que le code actuel ne le fait pas. Le plan interdit de l’introduire à chaque accès.
