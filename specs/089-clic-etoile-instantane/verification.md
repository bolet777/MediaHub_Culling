# Vérification — 089 Clic sur une étoile instantané

Date : 2026-12-18. Base : `e1e5bf9`. Commitée après le contrôle manuel ; l'objectif avec la fenêtre affichée passe à la 090.

## Changements

- `CullingCore/CatalogNoteSources.swift` :
  - `observeNoteSources` passe en `trackingConstantRegion` ;
  - ajout de `noteSources(forPhoto:)`, lecture par clé des cinq sources.
- `CullingCore/CatalogRatings.swift` : décodage d'une lecture de fichier isolé dans `fileRatingRead(from:)` (sans changement de résultat).
- `MediaHubCulling/NoteDisplayPins.swift` (nouveau, 48 lignes) : épingles de l'intention de Culling contre un instantané périmé.
- `MediaHubCulling/AppModel.swift` (+22 lignes) :
  - `rate` appelle `showCommittedNote` après la mise en file de l'écriture du fichier ;
  - `applyNoteSources` passe l'instantané par `NoteDisplayPins.protect` ;
  - les épingles sont vidées au changement de bibliothèque.

## Mesures (SC-001, SC-002)

`CULLING_MEASURE_TESTS=1 swift test -c release -Xswiftc -enable-testing --filter StarClickMeasureTests`.
- Écriture dans les fichiers activée, JPEG 24 Mpx réel, photos synthétiques sans fichier.
- 15 clics par taille ; médianes, avec p90 ou maximum quand ils sont indiqués.
- « Plus long blocage » : plus long intervalle entre deux réveils d'une tâche du fil principal, du clic à l'écriture vérifiée.

| Version | Photos | Fil principal bloqué par le clic | Étoile affichée | Écriture vérifiée | Plus long blocage |
|---|---|---|---|---|---|
| Avant (`e1e5bf9`) | 81 102 | 142 ms (p90 151) | 166 ms (p90 175) | 683 ms | 143 ms (max 154) |
| Piste 3 seule | 81 102 | 10 ms | 225 ms | 352 ms | 26 ms (max 32) |
| **Pistes 3 + 2 (089)** | 81 102 | **10 ms** (p90 13) | **10 ms** (p90 13) | 356 ms | 33 ms (max 45) |
| Avant (`e1e5bf9`) | 12 374 | 28 ms | 32 ms | 149 ms | 29 ms (max 35) |
| Piste 3 seule | 12 374 | 3 ms | 32 ms | 94 ms | 6 ms (max 9) |
| **Pistes 3 + 2 (089)** | 12 374 | **4 ms** | **4 ms** | 97 ms | 7 ms (max 8) |

Remarques :
- **Écart avec les 290 ms de l'évaluation.** L'évaluation mesurait avec l'écriture non autorisée : deux écritures dans le catalogue par clic (la note, puis l'écriture « à faire »). Écriture activée, il n'y en a qu'une ; d'où 142 ms avant la slice.
- **Écriture vérifiée deux fois plus rapide.** Son enregistrement dans le catalogue ne relit plus toute la bibliothèque dans le commit.
- **Blocages restants (33 à 45 ms).** Ils viennent de l'application de chaque relecture complète sur le fil principal (comparaison de dictionnaires), après le clic. Ils sont hors du clic et sous l'objectif ; la spec les laisse hors périmètre.
- **Limite.** Le dessin SwiftUI n'est pas mesuré.

## Tests (SC-003)

- `CatalogNoteSourcesTests.testOnePhotoReadMatchesItsEntryInTheLibrarySnapshot` : trois photos (note + lecture + échec d'écriture ; effacement ; rien).
- `NoteDisplayPinsTests` (5) : instantané périmé, confirmation, expiration, effacement épinglé, état du fichier jamais épinglé.
- `StarClickDisplayModelTests` (3) : étoile et retrait visibles au retour du clic ; cinq clics rapides sans retour à une note plus ancienne ; deux photos notées coup sur coup.
- `StarClickMeasureTests` : mesure seulement, hors passe complète sans `CULLING_MEASURE_TESTS=1`.

Sabotages, dans une copie jetable du dépôt (supprimée ensuite) :

| Sabotage | Détecté par |
|---|---|
| 1. `rate` n'appelle plus `showCommittedNote` | `StarClickDisplayModelTests` (4 échecs) |
| 2. `applyNoteSources` n'appelle plus `protect` | `testQuickClicksNeverShowAnOlderNoteAgain`, 3 fois sur 3 : la relecture périmée est réelle |
| 3. épingle sans expiration | `testAPinOlderThanItsLifetimeGivesWayToTheSnapshot` |
| 4. lecture par clé sans `fileWrites` | `testOnePhotoReadMatchesItsEntryInTheLibrarySnapshot` |
| 5. retour à `.tracking` | `CatalogNoteSourcesTests.testAWriteDoesNotWaitForTheLibraryReread` (profils core et fast, 5 000 photos, environ 1 s). Écriture 0,4 ms contre relecture 129 ms à 20 000 photos ; en `.tracking`, l'écriture coûte une relecture. Le test compare des minimums, avec une marge de 4 : pas de seuil en millisecondes |

## Tests adaptés

Huit tests attendaient l'étoile, puis vérifiaient sans attendre la décision « Conservée » posée par la première étoile, ou une lecture de fichier écrite à côté. L'étoile étant maintenant immédiate, elle ne sert plus de point d'attente. Ces tests attendent désormais aussi la décision, ou la lecture du fichier. Aucune assertion n'a été retirée ni affaiblie.

- `RatingModelTests`
- `FilterBarModelTests` (aide `rate`)
- `DecisionPresentationTests`
- `InspectorRatingClickTests`
- `NoteFilterModelTests`

Dans l'app, la décision arrive au tour suivant du fil principal, quelques millisecondes après l'étoile. Elle n'est pas publiée par clé : la règle « jamais une copie optimiste » des décisions reste intacte.

`Tests/Support/localization-literal-ceiling.json` : entrée `NoteDisplayPins.swift: 0`.

## Passe complète (SC-004)

`./Scripts/test.sh full` : **2 631 réussis, 89 sautés, 0 échec** (après l'ajout du test contre le retour à `.tracking`).

## Contrôle manuel (à faire par l'auteur)

Sur Librairie, dans l'app de dev :
1. Cliquer des étoiles sur plusieurs photos, vite : l'étoile suit sans délai et ne revient jamais à une valeur précédente.
2. L'écriture dans le fichier se fait toujours.
3. Le filtre par note suit.
4. La décision « Conservée » apparaît avec la première étoile.

## Contrôle manuel du 2026-12-18 : objectif non atteint dans l'app

L'auteur a testé l'app installée, qui contient bien la 089 (binaire de 11 h 47). L'étoile suit, mais avec un délai, et le gain de vitesse n'est pas perceptible.

Cause : la mesure ci-dessus ne compte pas le dessin. `MEDIAHUB_MEASURE_STAR_WINDOW=1` affiche la fenêtre de l'application (`AppWindowRoot`) pendant la mesure :

| Version, fenêtre affichée | Photos | Bloqué au clic (avec le 1er dessin) | Étoile | Plus long blocage |
|---|---|---|---|---|
| Avant (`e1e5bf9`) | 81 102 | 316 ms | 521 ms | 318 ms (max 334) |
| 089 | 81 102 | 194 ms | 194 ms | 271 ms (max 386) |
| Avant (`e1e5bf9`) | 12 374 | 66 ms | 108 ms | 67 ms |
| 089 | 12 374 | 46 ms | 46 ms | 58 ms |

Échantillon du fil principal pendant les clics, à 81 102 photos (`sample`, 8 s). Presque tout le temps actif est dans le dessin SwiftUI, qui est relancé par chaque `@Published` modifié. Part de chaque poste dans ce temps de dessin :

| Poste | Part | Fichier |
|---|---|---|
| `displayedRatingKeys` : dictionnaire des 81 102 notes, recalculé à chaque dessin pour la grille | 24 % | `LibraryWindow.swift:716`, `AppModel.swift:879` |
| `noteFilterCounts` : décompte des notes sur toute la bibliothèque, section du filtre par note | 23 % | `NoteFilterSection.swift:142`, `AppModel.swift:883` |
| `PhotoGrid.updateNSView` : parcours de toutes les photos pour la sélection | 14 % | `PhotoGridView.swift:122-328` |
| `PreviewBody.content` : dont `actionTargetPhotoIDs()`, parcours de toutes les photos | 8 % | `PhotoPreview.swift:128` |
| Inspecteur (lignes, en-tête, panneau de décision) | ~11 % | |

Un clic provoque plusieurs dessins, chacun avec ces recalculs : l'étoile, puis la décision, la relecture complète, et les états « en cours » puis « vérifiée » de l'écriture.
