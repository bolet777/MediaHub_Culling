# Mesures du cache de vignettes, après les plafonds

**Date** : 2026-12-06. **Machine** : la même que [measures.md](measures.md) — Mac17,8, Apple M5 Pro, 64 Gio (`68719476736`), macOS 26.7.3 build `25G342`. Alimentation non relevée.

Harnais jetable, compilé `swiftc -parse-as-library -O` avec les sources du cache, hors du dépôt (`/tmp/mh-thumb-measure-after`). Dossier sous le répertoire temporaire, supprimé à la fin. Pas de photothèque, pas de `~/Library/Caches`.

Les octets **comptés** sont `ThumbnailLoader.accountedDecodedBytes` : la somme des tampons retenus (`bytesPerRow × height`). La résidence est `task_info` / `resident_size` du processus. Les deux ne se confondent pas.

## 1. Mille vignettes, trois essais

Mêmes formes que la campagne A : 400 paysages 1600×1200, 250 portraits 1200×1600, 150 panoramas 2000×640, 100 carrés 1400×1400, 60 petites 700×500, 40 images en orientation 6. Côté 512. Un dossier de cache neuf par essai. Cinq passages sur les mêmes clés. Un second chargeur du même dossier sert à vérifier que la somme est partagée.

| Essai | Génération, médiane | Octets comptés | Résidence avant → après | Disque, fin passe 1 et fin passe 5 | Relecture disque, médiane | Lecture mémoire synchrone |
|---|---|---|---|---|---|---|
| 1 | 10,44 ms | 267 845 632 (255,4 Mio) | 12,3 → 446,8 Mio, delta 434,5 Mio | 1 000 JPEG, 5 894 138 octets, delta **0** | 0,69 ms | 0,0407 ms |
| 2 | 10,40 ms | 267 845 632 | 170,0 → 448,4 Mio, delta 278,3 Mio | identique, delta **0** | 0,69 ms | 0,0408 ms |
| 3 | 10,40 ms | 267 845 632 | 169,9 → 448,0 Mio, delta 278,0 Mio | identique, delta **0** | 0,69 ms | 0,0408 ms |

Le second chargeur lit exactement les mêmes 267 845 632 octets. Le plafond n’est pas doublé.

La base d’avant était 558,4 Mio comptés pour 800 images, et un disque qui ne redescendait pas. Ici la somme reste sous 256 Mio (268 435 456 octets) aux trois essais. Vingt balayages donnent 7 920 présences en mémoire, donc 396 vignettes retenues, pas 800.

La résidence du premier essai dépasse les octets comptés d’environ 179 Mio. Ce delta n’est pas le cache : le processus contient aussi le décodage en cours, l’allocateur et les images déjà relâchées. Les essais 2 et 3 partent d’un processus déjà chargé, leur delta de résidence n’est pas une seconde copie du cache.

## 2. Variantes, un essai

Sur l’essai 3, après les cinq passages : côté 256 pour 200 images, côté 1024 pour 80, puis 80 sources réécrites (1500×1100, nouvelle taille et nouvelle date).

| Étape | Médiane | Disque | Octets comptés |
|---|---|---|---|
| Côté 256, 200 images | 11,47 ms | — | — |
| Côté 1024, 80 images | 23,08 ms | 1 280 JPEG, 7 890 477 octets | 268 369 920 |
| 80 sources réécrites | 13,05 ms | 1 360 JPEG, 8 383 966 octets | 265 912 320 |

Le nombre de fichiers rejoint la campagne d’avant (1 280, puis 1 360). Le dossier reste à 8,4 Mio, très en dessous de 1 Gio. Les octets comptés restent sous 256 Mio.

## 3. Échantillon bruité, cinq essais

24 JPEG 1600×1200, qualité 0,85, même générateur que la campagne B. Ce n’est toujours pas un plafond garanti pour des photos réelles.

| Essai | Génération, médiane | Fichiers | Octets comptés | Relecture disque, médiane | Mémoire synchrone |
|---|---|---|---|---|---|
| 1 | 18,67 ms | 24, 2 879 512 octets | 18 874 368 | 1,10 ms | 0,0163 ms |
| 2 | 18,41 ms | identique | identique | 1,10 ms | 0,0164 ms |
| 3 | 18,73 ms | identique | identique | 1,08 ms | 0,0162 ms |
| 4 | 18,64 ms | identique | identique | 1,09 ms | 0,0162 ms |
| 5 | 18,66 ms | identique | identique | 1,07 ms | 0,0164 ms |

Les cinq essais tiennent les seuils de la section 8 de measures.md : relecture disque ≤ 5 ms, génération ≤ 32 ms, lecture mémoire ≤ 0,05 ms. La taille des fichiers est celle de l’échantillon d’avant (2 879 512 octets), pas une nouvelle borne.

## 4. Seuils

| Critère | Seuil | Avant | Après |
|---|---|---|---|
| Mémoire comptée après 1 000 chargements | ≤ 256 Mio | 558,4 Mio | 255,4 Mio, trois essais, somme partagée |
| Disque, cinq passages, mêmes clés | delta ≤ 1 Mio et ≤ 1 Gio | croissance seulement si la clé change | delta 0, trois essais |
| Disque après variantes et sources modifiées | ≤ 1 Gio | 8,0 Mio, non bornés | 8,4 Mio, 1 360 JPEG |
| Relecture disque bruitée | ≤ 5 ms | 1,14 ms | 1,07 à 1,10 ms |
| Génération bruitée | ≤ 32 ms | 15,92 ms | 18,41 à 18,73 ms |
| Mémoire synchrone | ≤ 0,05 ms | 0,016 ms | 0,016 ms sur l’échantillon bruité ; 0,041 ms sur le parcours de 1 000 |

## 5. Ce que ces chiffres ne disent pas

La première écriture d’une vignette unie est plus lente qu’avant : médiane 10,4 ms contre 3,37 ms. Une variante ou une source réécrite paie le même coût (environ 11 à 23 ms selon le côté, contre 1,56 à 13,6 ms). C’est l’index de récence, réécrit sur le chemin du premier fichier, pas le défilement d’une vignette déjà prête. Les relectures, elles, restent dans les seuils.

Les images sont synthétiques. L’échantillon bruité n’est pas un maximum de photo réelle. 128 Mio et 512 Mio n’ont pas été remesurés. La détection d’un fichier remplacé à taille et date égales reste hors périmètre. La résidence du processus n’est pas le budget du cache.

## 6. Fil de la grille pendant la première génération

Sonde jetable, hors du dépôt (`/tmp/mh-031-grid`), compilée `swiftc -parse-as-library -O` avec les mêmes sources. Quarante JPEG temporaires 1200×800, dossier de cache temporaire, supprimés à la fin. Un minuteur sur le fil principal, toutes les 1 ms, mesure l’écart entre deux réveils. Les chargements sont lancés comme `PhotoGridView.collectionView(_:willDisplay:forRepresentedObjectAt:)` : l’appel part du fil principal, et `PhotoItem.startLoading` crée une `Task` non isolée autour de `ThumbnailLoader.load`.

| Mesure | Valeur |
|---|---|
| Appels partis du fil principal | 40 / 40 |
| Tâches dont le début ou la fin est sur le fil principal | 0 / 40 |
| Durée murale de la génération | 109 ms |
| Somme des durées de génération (quatre décodages en parallèle) | 2 264 ms |
| Médiane d’une génération, index compris | 59 ms |
| Plus longue génération | 108 ms |
| Plus grand écart du fil principal pendant cette génération | 1,23 ms |
| 95e centile de cet écart | 1,21 ms |
| Une réécriture d’index appelée, elle, sur le fil principal | 3,82 ms, et l’écart du minuteur monte à 3,83 ms |

Le coût de l’index est dans les 59 ms de génération, sur les tâches d’arrière-plan. Pendant ces 109 ms, le fil principal se réveille encore environ chaque milliseconde. La même réécriture, quand on l’appelle directement sur ce fil, s’y voit : l’écart du minuteur passe de 1,2 ms à 3,8 ms. `configure` lit `memoryImage(for:)`, qui met à jour la récence en mémoire et n’écrit pas l’index.
