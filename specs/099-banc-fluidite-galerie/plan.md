# Plan : banc de fluidité de la galerie (099)

**Spécification** : [spec.md](spec.md). **Chantier** : [docs/08-chantier-fluidite-galerie.md](../../docs/08-chantier-fluidite-galerie.md), slice G1.

## Approche

Un test de mesure opt-in héberge la vraie fenêtre (`AppWindowRoot`) sur une bibliothèque synthétique et pilote le défilement de la grille au rythme de l'écran. Une instrumentation légère, éteinte par défaut, compte et chronomètre les étapes de la chaîne d'affichage et de la chaîne des vignettes. Un script lance plusieurs exécutions et agrège les résultats.

Aucun comportement de l'application ne change : l'instrumentation n'ajoute ni publication, ni texte visible, ni écriture.

## Pièces

| Pièce | Cible | Rôle |
|---|---|---|
| `Sources/CullingMedia/GalleryTrace.swift` | CullingMedia | Intervalles `OSSignposter` (catégorie `Gallery`) et compteurs agrégés. Éteint sauf `MEDIAHUB_GALLERY_TRACE=1`. |
| Points de mesure dans `ThumbnailLoader`, `ThumbnailDiskIndex`, `PhotoGridView`, `PhotoGridCells`, `AppModel.recomputeDisplayedPhotos`, `ToolbarSearchFieldWidth` | CullingMedia, MediaHubCulling | Une ligne `begin`/`end` ou `count` par étape. Deux accesseurs de test (`photoIDForTesting`, `hasImageForTesting`) sur les cellules. |
| `Tests/MediaHubCullingTests/GalleryFluidityMeasureTests.swift` | tests | Le banc : installation, phases, sortie JSONL. |
| `Tests/MediaHubCullingTests/GalleryBenchSupport.swift` | tests | Réglages, conditions, mémoire, cache du système, hôte compteur, pilote de défilement, suivi des vignettes, publications d'analyse simulées. |
| `Scripts/gallery-bench.sh` | script | `run` (exécutions répétées, instrumentation allumée, éteinte ou les deux), `profile` (enregistrement Instruments d'une phase), `report`. |
| `Scripts/gallery-bench-report.py` | script | Médiane [min–max] par taille, phase et instrumentation. |

## Phases du banc

Même distance de défilement dans les deux modes : environ 200 photos réelles parcourues, aller puis retour.

1. `name-cold` : « Nom », originaux retirés du cache du système, aucune vignette.
2. `name-warm` ×3 : mémoire de l'application chaude.
3. `idle`, `idle-analysis` : fenêtre affichée, sans défilement, 11 s : plancher du retard de reprise du fil principal, sans puis avec publications.
4. `content-cold` : « Contenu » (recherche réelle, vecteurs semés), originaux jamais lus.
5. `content-warm` ×3.
6. `content-disk`, `name-disk` : mémoire de l'application vidée (`discardDecodedImages`), vignettes sur disque gardées.
7. `name-analysis` ×2, `content-analysis` ×2 : publications de progression d'analyse à 20 photos/s (débit mesuré par la 044).
8. `content-analysis-frozen` ×2 : même cadence, avancement figé (sépare le coût de la publication de celui du texte).
9. `endurance` : alternance des modes, mémoire suivie.

## Contrôle de constitution

| Principe | Respect |
|---|---|
| II (SwiftUI / AppKit) | Inchangé. Le banc héberge la vraie fenêtre. |
| III (originaux) | Aucun original de l'auteur lu ni écrit. Les originaux du banc sont des JPEG synthétiques dans un dossier temporaire. |
| IV (familles de données) | Aucune donnée ajoutée au catalogue de l'auteur. |
| V (fil principal) | Aucun travail ajouté au fil principal quand l'instrumentation est éteinte : `begin` rend `nil` après une lecture de constante. Allumée : un verrou et une addition par point. |
| VI (tests) | Données synthétiques et temporaires seulement. Aucune durée n'est assertée. Le banc ne tourne qu'avec `CULLING_MEASURE_TESTS=1`, et son nom finit par `MeasureTests` : les profils `integration` et `ui` de `Scripts/test.sh` l'excluent. |
| VII (localisation) | Aucun texte visible. Les noms de compteurs sont des identifiants anglais, hors du cliquet des littéraux français. |
| VIII (mesure, état global) | État global justifié : `GalleryTrace.Store` est un magasin de compteurs de diagnostic, possédé par `GalleryTrace`, protégé par un `NSLock`, remis à zéro par le banc ; `@unchecked Sendable` y est justifié par ce verrou (commentaire en place). Pas de nouveau cache. Les fichiers restent sous 500 lignes, sauf `AppModel.swift` (une ligne ajoutée, sous le plafond de `AppModelLineCeilingTests`). |

## Cache du système de fichiers sans `sudo`

Mesuré sur APFS (macOS 26.7.3) : une écriture `F_NOCACHE`, alignée ou non, laisse les pages en cache. `msync(MS_INVALIDATE)` sur une projection du fichier les retire (0 % résident ensuite, vérifié par `mincore`). Le banc l'applique à ses propres fichiers juste avant chaque phase froide et relève la part résidente. Le cache des autres fichiers n'est pas touché.

## Limites connues du banc

- Le défilement est piloté par programme (`scroll(to:)` à chaque image), pas au trackpad : pas de défilement réactif d'AppKit, pas d'inertie.
- L'analyse est simulée par ses publications seulement : la charge CPU de l'encodeur et des lectures n'est pas reproduite.
- Les entrées sans fichier ne sont jamais affichées (zone hors parcours) : elles pèsent sur le catalogue et la liste, pas sur les miniatures.
- Les originaux synthétiques sont sur le SSD interne ; ceux de l'auteur sont sur un SSD externe.
- La recherche « Contenu » du banc trouve 200 photos sur une petite part analysée : la ligne d'état affiche le bandeau « Seulement n % … analysées ». D'autres états de la ligne ne sont pas couverts.
