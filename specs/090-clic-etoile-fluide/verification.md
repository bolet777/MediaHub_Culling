# Vérification — 090 Clic sur une étoile fluide

Date : 2026-12-18. Base : `aa5a06b` (089). Close le 2026-12-18 : commits `dd31b52`, `32aa5db`, `eb1ff21`, puis commit de clôture.

## Mesures, fenêtre affichée

`CULLING_MEASURE_TESTS=1 MEDIAHUB_MEASURE_STAR_WINDOW=1 swift test -c release -Xswiftc -enable-testing --filter StarClickMeasureTests`. Médianes de 15 clics, écriture dans les fichiers activée. « Plus long blocage » : plus long intervalle sans réveil du fil principal, du clic à l'écriture vérifiée.

| Étape | 81 102 : clic + 1er dessin | 81 102 : plus long blocage | 12 374 : clic | 12 374 : plus long blocage |
|---|---|---|---|---|
| Avant 089 (`e1e5bf9`) | 316 ms | 318 ms | 66 ms | 67 ms |
| 089 (`aa5a06b`) | 194 ms | 271 ms | 46 ms | 58 ms |
| Étape 1 : index des notes | 102 ms | 231 ms | 32 ms | 48 ms |
| + index non invalidé par une photo relue, cible des gestes en mémoire | 82 ms | 162 ms | 30 ms | 38 ms |
| + grille sans parcours complet, `fileWriteInFlight` non publié (étape 2) | 70 ms | 148 ms | 32 ms | 35 ms |
| Étape 3.1 : inspecteur, photos et entrées trouvées par identifiant | 29 ms | 86 ms | 21 ms | 24 ms |
| Étape 3.2 : `settleAgreedNotes` partiel (**non retenu**) | 30 ms | 85 ms | 22 ms | 25 ms |
| Étape 3.3 : diff de la grille en une passe si les identifiants sont inchangés | **28-30 ms** | **79-80 ms** | 21 ms | 23 ms |

Objectif (< 50 ms par dessin à 81 102 photos) : **non atteint**.

## Ce qui reste (échantillon du fil principal, 8 s de clics)

Les échantillons sont pris toutes les 1 ms : un nombre d'échantillons vaut à peu près des millisecondes sur ces 8 s.

| Poste | Échantillons | Cause |
|---|---|---|
| Inspecteur, `PreviewBody` | ~810 | Recherches linéaires répétées à chaque dessin : `selectedPhoto` (`photos.first`), `PreviewBody.photo`, `pairContext` (`browseEntries.first`, puis `capturePairs.first`) |
| `settleAgreedNotes`, à chaque relecture | ~283 | Parcourt les 81 102 lectures de fichier, alors que la relecture ne change que quelques photos |
| `applyNoteSources`, comparaisons de dictionnaires | ~190 | Comparaison complète de cinq dictionnaires à chaque relecture |
| Grille, `GridUpdatePlan` | ~195 | Diff complet des 81 102 photos à chaque dessin |

## Changements

- `NoteDisplayIndex.swift` (nouveau) : clés de la grille et décomptes du filtre par note, avec mise à jour photo par photo.
- `AppModel.swift` :
  - `displayedRatingKeys` et `noteFilterCounts` lisent l'index ;
  - l'index est invalidé par un changement d'identifiants des photos ou d'une source de la note ;
  - il est mis à jour photo par photo au clic, et à la relecture quand elle change au plus 1 000 photos ;
  - `actionTargetPhotoIDs` est gardé en mémoire ;
  - `fileWriteInFlight` n'est plus publié : un signal n'est envoyé que si le menu de la note change.
- `PhotoGridView.swift` :
  - positions par identifiant, recalculées seulement si la liste des identifiants change ;
  - rôle de sélection rafraîchi sur les seules cellules visibles (`willDisplay` couvre celles qui apparaissent).

## Tests

- `NoteDisplayIndexTests` (3) : reconstruction, 500 mises à jour aléatoires, photo hors bibliothèque.
- `StarClickDisplayModelTests.testGridKeysAndNoteCountsFollowTheClickAndTheReread`.

Sabotages dans une copie jetable, tous détectés :

| Sabotage | Détecté par |
|---|---|
| La mise à jour ne retire plus l'ancienne note des décomptes | `testUpdatesKeepTheIndexEqualToTheFullComputation`, `testGridKeysAndNoteCountsFollow…` |
| Le clic ne met plus l'index à jour | `testGridKeysAndNoteCountsFollow…` |
| La relecture ne met plus l'index à jour | `testGridKeysAndNoteCountsFollow…` |

Passe complète : **2 635 réussis, 89 sautés, 0 échec**.

Note d'audit : `@Observable` ajouté comme remède de fond à `docs/06-audit-complexite-et-slices.md`.

## Étape 3.1 — inspecteur par identifiant

`photo(withID:)` et les nouveaux `browseEntry(identity:)` / `browseEntry(containing:)` lisent des tables identifiant → position. Elles sont recalculées seulement si la liste des identifiants change (photos) ou si les entrées changent. Elles remplacent les recherches linéaires du chemin de dessin :
- `selectedPhoto`, `PreviewBody.photo`, `InspectorHeader.member` ;
- `consultedFile`, `entryIdentity`, `pairContext`, `pairForSelection` ;
- `noteWriteReportForSelection`, `coupleFileNames`.

Nuance : `entryIdentity` cherchait la première entrée qui a cet identifiant pour identité *ou* pour membre ; il cherche maintenant d'abord par identité, puis par membre. Le résultat ne diffère que si une photo est à la fois l'identité d'une entrée et membre d'une autre, ce que le découpage en entrées (une photo par entrée) ne produit pas.

Clic **29 ms** : objectif atteint pour le clic. Plus long blocage **86 ms** : pas encore. Passe complète : **2 635 réussis, 89 sautés, 0 échec**.

## Étape 3.2 — `settleAgreedNotes` partiel : sans gain mesuré, non retenu

Fait selon la demande : la règle de la 072 a d'abord été extraite telle quelle dans `AgreedNotesCheck`, puis un test d'équivalence l'a vérifiée. Ce test compare la vérification partielle à la complète sur 40 × 60 relectures aléatoires (notes, effacements, lectures de fichier, accords ; rapprochements réussis ou échoués). Trois sabotages ont été détectés : photos signalées la fois précédente oubliées, accord non comparé, aucun rapprochement.

Mesure : `settleAgreedNotes` disparaît de l'échantillon, mais le diff des quatre dictionnaires qu'il demande coûte presque autant. Le banc compte désormais aussi le temps occupé par clic (somme des retards du fil principal au-delà de la milliseconde attendue) :

| | Plus long blocage | Occupé par clic |
|---|---|---|
| Sans le point 2 | 86 ms | 411 ms |
| Avec le point 2 | 85 ms | 401 ms |

L'écart est dans le bruit : point non commité, conformément à la règle « un commit par point qui apporte un gain mesuré ». Le code et ses tests sont conservés dans [point2-settle-partiel.patch](point2-settle-partiel.patch).

Reste du point 2 : `StarClickDisplayModelTests.testAFileReadThatAgreesWithTheLocalNoteRecordsTheAgreement`. Il fabrique un accord resté faux, comme une ligne ancienne, et vérifie qu'une relecture le refait. Il passe sur le code d'origine et comble un trou de couverture préexistant : aucun test de l'application ne couvrait ce rapprochement. Le sabotage « aucun rapprochement » le fait échouer.

## Étape 3.3 — diff de la grille

`GridUpdatePlan.make` : quand les identifiants sont les mêmes et dans le même ordre (photo relue après une écriture), une seule passe compare les photos position par position. Le contrôle des doublons est gardé ; le résultat est le même que le calcul général. Il est vérifié par le modèle de référence existant (`testRandomSequencesAgainstTheReferenceModel`, propriétés P2, P5 et P8), plus un cas de doublon dans le même ordre.

Gain modeste mais reproduit : plus long blocage 85-86 → 79-80 ms (deux mesures), temps occupé 411 → 404-406 ms. Passe complète : **2 636 réussis, 89 sautés, 0 échec**.

## Bilan de l'étape 3

- **Clic** : 70 → **28-30 ms**, objectif atteint.
- **Plus long blocage** : 148 → **79-80 ms**, objectif **non atteint**.

## Clôture (2026-12-18)

Test à l'usage par l'auteur : le clic est fluide sur Librairie.

- **Clic sur une étoile : 29 ms**, fenêtre affichée, 81 102 photos. Objectif (< 50 ms) **atteint**.
- **Plus long blocage du fil principal : 80 ms**. Objectif de 50 ms **non atteint**. Il vient des relectures qui suivent le clic : notes (`applyNoteSources`, `settleAgreedNotes`), puis photos après l'écriture (`recomputeDisplayedPhotos`, plan de la grille). Remède de fond : passer `AppModel` à `@Observable`, noté dans l'audit (`docs/06-audit-complexite-et-slices.md`).
- Le point 2 (`settleAgreedNotes` partiel, sans gain mesuré) reste disponible dans [point2-settle-partiel.patch](point2-settle-partiel.patch), non appliqué. Piste notée : le reprendre en calculant une seule fois par relecture les photos changées, au lieu de comparer plusieurs fois les mêmes dictionnaires.
