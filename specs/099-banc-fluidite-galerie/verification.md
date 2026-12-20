# Vérification : banc de fluidité de la galerie (099)

État au 2026-12-20 : **validée par l'auteur comme banc de référence synthétique, avec ses limites documentées**. G1 donne une cause démontrée dans le banc, pas encore une explication exhaustive du symptôme réel. Commit local unique, sans push.

## 1. Tests automatisés

- `swift build` : réussi (Debug). Build Release des tests (`swift build --build-tests -c release -Xswiftc -enable-testing`) : réussi.
- `./Scripts/test.sh full` (2026-12-20, 116 s) : 2 843 cas réussis, 91 sautés, **1 échec**.
  - L'échec : `LocalizationLiteralCeilingTests.testVisibleLiteralCountsRespectCeilings`, « Sources/MediaHubCulling/ToolbarSegmentedControl.swift: 0 littéraux sans plafond (ajouter à localization-literal-ceiling.json) ». Ce fichier vient du commit `3aa0e20`, antérieur à la 099, et la 099 ne le modifie pas. **Reproduit sur le commit de base** : même test, même message, dans un worktree propre de `3aa0e20` (2026-12-20, `swift test --filter LocalizationLiteralCeilingTests`). Échec préexistant, hors périmètre ; le plafond des littéraux n'est pas modifié pour rendre la suite verte. Sa correction éventuelle est distincte de la 099. Le nouveau fichier `GalleryTrace.swift` ne déclenche pas le cliquet.
  - `AppModelLineCeilingTests` : vert (une ligne ajoutée à `AppModel.swift`, sous le plafond).
- Le banc `GalleryFluidityMeasureTests` est sauté dans cette passe (`CULLING_MEASURE_TESTS` absent), comme prévu. Son nom finit par `MeasureTests` : les profils `integration` et `ui` l'excluent aussi.

## 2. Banc

- Passage de contrôle à 2 000 entrées, puis M0 (3 exécutions × 3 tailles, 198 passages) et coût de l'instrumentation (6 exécutions à 100 000, 108 passages) : toutes réussies, aucune assertion de validité en échec (résultat « Contenu » obtenu et limité à la zone `a2/`, aucune entrée sans fichier affichée).
- État froid du cache du système vérifié : 0 % des pages des originaux résidentes avant chaque phase froide, dans toutes les exécutions.
- Instrumentation éteinte : aucune publication ni mise en page différente de l'instrumentation allumée (§3 de [measures.md](measures.md)).
- Définitions vérifiées (§2.0 de [measures.md](measures.md)) : les intervalles sont ceux des rappels du pilote, pas les images présentées ; le « retard de reprise » a un plancher de 6 à 8 ms sans défilement (phase `idle` ajoutée au banc, deux exécutions à 10 000).

## 3. Données de l'auteur

- Aucun accès à la photothèque, au catalogue ni au cache de vignettes de l'auteur pendant G1. Aucun `sudo`, aucun `purge`.
- L'éviction `msync(MS_INVALIDATE)` ne vise que les fichiers temporaires du banc.
- Le relevé « Réel » cité dans docs/08 (cache de vignettes, empreinte de l'application en cours) a été fait en lecture seule lors de l'analyse (docs/08, §5).

## 4. Non fait, à la main

- Relevé sur « Librairie » au trackpad avec Instruments ([quickstart.md](quickstart.md), section « Relevé sur la vraie bibliothèque ») : non fait. Il demande les gestes de l'auteur.
- Mesure de mémoire sur 30 minutes : non faite (série prolongée de quelques minutes seulement).
- Écran à 60 Hz : non mesuré.

## 5. Changements de code

Instrumentation seulement, éteinte par défaut (`MEDIAHUB_GALLERY_TRACE=1` pour l'allumer) :

- nouveau `Sources/CullingMedia/GalleryTrace.swift` ;
- une à trois lignes de mesure dans `ThumbnailLoader`, `ThumbnailDiskIndex`, `PhotoGridView`, `PhotoGridCells`, `AppModel.recomputeDisplayedPhotos`, `ToolbarSearchFieldWidth` ;
- deux accesseurs de lecture pour le banc sur les cellules (`photoIDForTesting`, `hasImageForTesting`).

Aucun texte visible, aucune publication, aucun ordre d'exécution modifié.
