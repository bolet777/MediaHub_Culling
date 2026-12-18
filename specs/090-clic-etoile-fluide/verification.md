# Vérification — 090 Clic sur une étoile fluide (en cours)

Date : 2026-12-18. Base : `aa5a06b` (089). Étapes 1 et 2 commitées ; étape 3 en cours.

## Mesures, fenêtre affichée

`CULLING_MEASURE_TESTS=1 MEDIAHUB_MEASURE_STAR_WINDOW=1 swift test -c release -Xswiftc -enable-testing --filter StarClickMeasureTests`. Médianes de 15 clics, écriture dans les fichiers activée. « Plus long blocage » : plus long intervalle sans réveil du fil principal, du clic à l'écriture vérifiée.

| Étape | 81 102 : clic + 1er dessin | 81 102 : plus long blocage | 12 374 : clic | 12 374 : plus long blocage |
|---|---|---|---|---|
| Avant 089 (`e1e5bf9`) | 316 ms | 318 ms | 66 ms | 67 ms |
| 089 (`aa5a06b`) | 194 ms | 271 ms | 46 ms | 58 ms |
| Étape 1 : index des notes | 102 ms | 231 ms | 32 ms | 48 ms |
| + index non invalidé par une photo relue, cible des gestes en mémoire | 82 ms | 162 ms | 30 ms | 38 ms |
| + grille sans parcours complet, `fileWriteInFlight` non publié (étape 2) | 70 ms | 148 ms | 32 ms | 35 ms |
| Étape 3.1 : inspecteur, photos et entrées trouvées par identifiant | **29 ms** | **86 ms** | 21 ms | 24 ms |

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
