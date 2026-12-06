# Vérification — 031

**Date** : 2026-12-06. **Statut** : **close le 2026-12-06, avec réserves**. Tous les critères ne sont pas validés. Commit local, aucun push, aucune installation dans `/Applications`. Les scripts de lancement et d’installation ne sont pas modifiés. Les photos, catalogues et caches personnels ne sont pas touchés.

## Livré

Budgets partagés par les chargeurs d’un même dossier : 256 Mio de tampons décodés, 8 Mio par entrée, 1 Gio de fichiers gérés, 2 Mio par fichier, 16 Mio de dépassement temporaire. La purge retire d’abord le moins récent non épinglé, protège l’entrée en cours d’usage, et ramène le dossier sous le plafond après le dépassement temporaire. Une entrée trop grande peut s’afficher sans rester dans le cache.

Les tests de ces règles passent : dépassement du plafond, ordre de récence, protection des épingles, pic d’écritures simultanées dans la tolérance puis retour sous le plafond durable.

## Mesures

Avant : [measures.md](measures.md). Après : [measures-after.md](measures-after.md). Même machine, images synthétiques temporaires. Après 1 000 chargements, 255,4 Mio comptés, trois essais, somme partagée entre deux chargeurs. Le disque des cinq passages ne bouge pas. La résidence du processus n’est pas ce budget. L’échantillon bruité n’est pas un plafond de photo réelle. 128 Mio et 512 Mio n’ont pas été comparés dans la même campagne. La première écriture paie l’index (médiane environ 10,4 ms sur les images unies, contre 3,37 ms avant).

## Suite

`swift build` réussit. `swift test` du 2026-12-06, une fois : `MediaHubCullingTests` 707 tests, 9 ignorés, 0 échec ; `CullingMediaTests` 566 tests, 46 ignorés, 10 échecs ; `CullingCoreTests` 375 tests, 0 échec. Total 1 648 tests, 55 ignorés, 10 échecs. La case T017 enregistre cette exécution. Elle n’est pas la preuve d’une suite verte.

Ces dix assertions sont deux méthodes. Elles échouent de la même façon, deux fois, sur le checkout isolé de `a5b313444a0a9dd8ccd701dd277f7ffedf53c276`, et deux fois sur l’arbre de cette tranche, avec les mêmes fichiers de test. Le détail est dans [echecs-preexistants.md](echecs-preexistants.md). Leur correction n’est pas le travail de cette tranche.

## Sonde de réactivité

Quarante JPEG temporaires, hors de toute fenêtre. Les chargements ont la forme de `PhotoItem.startLoading`. Pendant 109 ms de génération, le plus grand écart du fil principal est 1,23 ms. Une réécriture d’index appelée sur ce fil occupe 3,82 ms et l’écart du minuteur monte à 3,83 ms. Cette sonde ne constitue pas un essai de défilement dans la fenêtre AppKit.

## Limite de clôture

La suite complète est en échec. Le défilement réel de la grille n’a pas été fait. Les images mesurées sont synthétiques.

Ces dix assertions ont été corrigées ensuite, sans modifier ce bilan, dans [032-note-write-repair](../032-note-write-repair/verification.md).
