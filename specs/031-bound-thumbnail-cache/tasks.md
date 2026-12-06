---
description: "Tâches pour borner et purger le cache de vignettes"
---

# Tasks: Borner et purger le cache de vignettes

**Input**: Design documents from `/specs/031-bound-thumbnail-cache/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/purge-vignettes.md, measures.md, quickstart.md

**Tests**: Demandés par la spécification. Les tests ont été écrits avant le code qu’ils décrivent. Les cases T001 à T017 sont cochées.

**Organization**: US1 borne la mémoire. US2 borne le disque. US3 protège les chemins et ne bloque pas la grille. US4 garde la régénération et les résultats périmés. US5 reprend le dossier existant.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier différent, sans dépendance envers une tâche inachevée de la même phase
- **[Story]**: US1…US5 dans les phases d’histoires seulement
- Chaque tâche nomme un fichier

## Path Conventions

Application existante : `Sources/CullingMedia/`, `Tests/CullingMediaTests/`. Pas de nouveau paquet. Pas de modification de `Scripts/`.

## Phase 1: Setup

**Purpose**: Fixer le périmètre avant d’écrire une règle.

- [x] T001 Relire `Sources/CullingMedia/ThumbnailLoader.swift` au commit `a5b313444a0a9dd8ccd701dd277f7ffedf53c276` ou au-dessus sans changement de ce fichier, et noter dans `specs/031-bound-thumbnail-cache/measures.md` si `countLimit`, `cacheKey` ou `writeToDisk` ont bougé depuis la mesure. Ne rien y changer dans cette tâche.

---

## Phase 2: Foundational

**Purpose**: Règles pures de budget et de chemin. Aucune histoire ne les redéfinit.

**⚠️ CRITICAL**: US1 à US5 appellent ces types.

- [x] T002 Écrire les tests qui échouent de `specs/031-bound-thumbnail-cache/data-model.md` dans `Tests/CullingMediaTests/ThumbnailCacheBudgetTests.swift` : admission mémoire, refus d’une entrée trop grande, ordre de récence, plafond disque, dépassement temporaire, et refus de chemin
- [x] T003 Faire passer T002 avec `Sources/CullingMedia/ThumbnailCacheBudget.swift`, en citant `specs/031-bound-thumbnail-cache/data-model.md` : `ThumbnailCost.decodedBytes`, `MemoryBudget.limitBytes`, `MemoryBudget.singleEntryLimitBytes`, `DiskBudget.limitBytes`, `DiskBudget.singleFileLimitBytes`, `DiskBudget.temporaryOvershootBytes`, `CacheEntry.key`, `CacheEntry.relativeName`, `CacheEntry.byteCount`, `CacheEntry.lastUsed`, `PathGuard`, `PurgeOutcome.withinBudget`, `PurgeOutcome.purged`, `PurgeOutcome.blockedByForeign`, `PurgeOutcome.refused`, `PurgeOutcome.incomplete`

---

## Phase 3: User Story 1 - Mémoire bornée (Priority: P1)

**Goal**: Au plus 256 Mio de tampons retenus, et pas d’entrée au-dessus de 8 Mio.

**Independent Test**: 1 000 chargements, un chargeur, somme des tampons ≤ 256 Mio.

- [x] T004 [P] [US1] Écrire les tests qui échouent du budget mémoire dans `Tests/CullingMediaTests/ThumbnailLoaderTests.swift` : après plus de 800 vignettes le total décodé reste ≤ `MemoryBudget.limitBytes`, une vignette au-dessus de `MemoryBudget.singleEntryLimitBytes` est rendue et non retenue, une vignette admissible chasse les moins récentes
- [x] T005 [US1] Faire passer T004 dans `Sources/CullingMedia/ThumbnailLoader.swift` en remplaçant le seul `countLimit` de 800 par `ThumbnailCacheBudget`. Citer `ThumbnailCost.decodedBytes`. Le plafond est celui du magasin partagé par les chargeurs du même dossier. Ne pas changer `ThumbnailRequest.cacheKey`.

---

## Phase 4: User Story 2 - Disque borné (Priority: P1)

**Goal**: 1 Gio, récence, pas de parcours du dossier à chaque lecture.

**Independent Test**: Le dossier redescend au plafond, et une seconde lecture d’une clé connue ne liste pas les fichiers.

- [x] T006 [P] [US2] Écrire les tests qui échouent de l’index dans `Tests/CullingMediaTests/ThumbnailCacheBudgetTests.swift` : mise à jour de récence sans liste, purge des plus anciens, fichier au-dessus de `DiskBudget.singleFileLimitBytes` non conservé, cinq passages sur les mêmes clés sans croissance utile
- [x] T007 [US2] Faire passer T006 avec `Sources/CullingMedia/ThumbnailDiskIndex.swift`. Citer `CacheEntry.lastUsed` et `CacheEntry.byteCount`. L’index est un fichier du dossier de cache, pas une table du catalogue.
- [x] T008 [US2] Brancher l’écriture et la purge de `contracts/purge-vignettes.md` dans `Sources/CullingMedia/ThumbnailLoader.swift` : remplacement atomique, temporaire enregistré, somme au plus `DiskBudget.limitBytes` une fois les écritures finies, dépassement au plus `DiskBudget.temporaryOvershootBytes` pendant les écritures déjà lancées

---

## Phase 5: User Story 3 - Purge sûre, hors de la grille (Priority: P2)

**Goal**: Aucun fichier hors du cache, grille non bloquée, bibliothèque indisponible conservée.

**Independent Test**: Original, sidecar, catalogue et cible d’un lien inchangés byte à byte pendant qu’une purge retire des vignettes.

- [x] T009 [P] [US3] Écrire les tests qui échouent des chemins dans `Tests/CullingMediaTests/ThumbnailLoaderTests.swift` : lien symbolique non suivi, dossier de cache qui est un lien et dont la cible sort de l’emplacement attendu, fichier inconnu laissé en place, original et sidecar hors dossier inchangés, issue `PurgeOutcome.refused` ou `PurgeOutcome.blockedByForeign` selon `data-model.md`
- [x] T010 [US3] Faire passer T009 dans `Sources/CullingMedia/ThumbnailCacheBudget.swift` et `Sources/CullingMedia/ThumbnailLoader.swift`. La purge est une tâche distincte du limiteur de quatre décodages. Une erreur de suppression rend `PurgeOutcome.incomplete` et n’empêche pas `load` de rendre une vignette déjà lue.
- [x] T011 [US3] Ajouter dans `Tests/CullingMediaTests/ThumbnailLoaderTests.swift` le cas d’une bibliothèque indisponible : ses clés récentes ne sont pas choisies comme victimes pour cette seule raison. Tenir cette règle dans `Sources/CullingMedia/ThumbnailDiskIndex.swift` sans lire le catalogue.

---

## Phase 6: User Story 4 - Régénération et résultats périmés (Priority: P2)

**Goal**: Fichier manquant ou illisible refait depuis l’original. Résultat annulé ignoré.

**Independent Test**: Corrompre un JPEG de cache, effacer un autre, annuler la demande de cellule. L’original n’est pas modifié.

- [x] T012 [P] [US4] Étendre `Tests/CullingMediaTests/ThumbnailLoaderTests.swift` : cache absent, cache illisible, original illisible, deux `load` simultanés de la même clé, fichier final unique
- [x] T013 [US4] Faire passer T012 dans `Sources/CullingMedia/ThumbnailLoader.swift` sans changer la signature de `load` ni `cacheKey`. Vérifier que `Tests/MediaHubCullingTests/PreviewControllerTests.swift` et `Sources/MediaHubCulling/PhotoGrid.swift` (`cancelLoading`) restent verts sans modification fonctionnelle.

---

## Phase 7: User Story 5 - Reprendre le cache existant (Priority: P3)

**Goal**: Pas de vidage. Une liste de reprise, puis la récence des dates de fichiers.

**Independent Test**: Un dossier prérempli au-dessus de 1 Gio garde les fichiers les plus récemment modifiés et n’est pas effacé d’abord.

- [x] T014 [P] [US5] Écrire les tests qui échouent de l’adoption dans `Tests/CullingMediaTests/ThumbnailLoaderTests.swift` : noms de 64 hexadécimaux adoptés, autres noms conservés comme obstacles, index illisible reconstruit une fois, temporaire enregistré sans écrivain retiré au passage suivant
- [x] T015 [US5] Faire passer T014 dans `Sources/CullingMedia/ThumbnailDiskIndex.swift`. Citer `CacheEntry.relativeName` et `CacheEntry.lastUsed`. Interdire une seconde liste du dossier tant que l’index reste lisible.

---

## Phase 8: Polish

**Purpose**: Comparaison d’occupation et passe finale. Uniquement après les histoires.

- [x] T016 Comparer l’occupation au protocole de `specs/031-bound-thumbnail-cache/measures.md`, section 8, sur un dossier temporaire, et écrire les chiffres dans `specs/031-bound-thumbnail-cache/measures-after.md`. Ne pas lancer l’application sur une photothèque personnelle et ne pas purger `~/Library/Caches/MediaHubCulling/thumbnails`.
- [x] T017 Lancer `swift test` une fois et `swift build` une fois. Ne pas modifier `Scripts/run-app.sh` ni `Scripts/install-app.sh`. `swift build` passe. `swift test` sort avec 10 assertions en échec dans deux méthodes déjà rouges sur `a5b3134` ; le détail est dans [echecs-preexistants.md](echecs-preexistants.md). La case cochée enregistre l’exécution, pas une suite verte.

---

## Dependencies

- T003 après T002. T005 après T003 et T004. T007 après T006. T008 après T005 et T007.
- T010 après T009 et T008. T011 après T010.
- T013 après T012 et T008. T015 après T014 et T008.
- T016 après T015. T017 après T016.
- US1 est le minimum livrable. US2 s’y ajoute sans changer la clé. US3, US4 et US5 s’appuient sur l’index de US2.

## Parallel examples

- T004 et T006 peuvent s’écrire en parallèle : fichiers de tests différents, après T003 pour T006 si les types du budget sont déjà là. T004 ne dépend que de l’intention de T003, pas de T006.
- T009, T012 et T014 peuvent s’écrire en parallèle une fois T008 a fixé le comportement de `load` à tester. Leur mise au vert (T010, T013, T015) reste séquentielle sur `ThumbnailLoader.swift` et `ThumbnailDiskIndex.swift`.

## Implementation strategy

D’abord le type pur et la mémoire (US1) : le gain de 558 Mio vers 256 Mio est déjà observable sans purge disque. Ensuite le plafond disque (US2), puis les gardes de chemin (US3) avant toute suppression réelle dans un test qui voit des fichiers voisins. US4 vérifie qu’on n’a pas cassé le repli actuel. US5 évite de vider le dossier de quelqu’un qui a déjà des vignettes.

Aucun commit n’est demandé par cette liste.
