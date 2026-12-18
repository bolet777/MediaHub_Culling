# Feature Specification: Clic sur une étoile instantané dans une grande bibliothèque

**Feature Branch**: `089-clic-etoile-instantane` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-18

**Status**: Terminée le 2026-12-18. Objectif atteint au niveau du modèle, pas avec la fenêtre affichée (194 ms) : suite en 090

**Input**: demande de l'auteur du 2026-12-18, après l'évaluation « pas de régression » : « Clic sur une étoile instantané sur Librairie (81 000 photos). Aujourd'hui, environ 290 ms avec le fil principal bloqué. Objectif : moins de 50 ms. Propose une spec en comparant : 1. regrouper les deux écritures du clic en une seule transaction ; 2. afficher l'étoile en mémoire tout de suite, sans attendre l'observation du catalogue ; 3. ne relire que les photos changées, ou faire la relecture hors du fil principal. Commence par la plus simple qui atteint l'objectif. »

## Cause mesurée

La note affichée vient d'une seule observation du catalogue, `observeNoteSources` (slice 070). Elle relit à chaque changement les cinq sources de la note de **toute** la bibliothèque : 81 102 lectures de note et 81 102 lignes de synchronisation pour Librairie.

Elle est déclarée avec `ValueObservation.tracking`. Pour ce mode, GRDB 7.12.1 ne sait pas si la région suivie peut changer. Il relit donc **sur la connexion d'écriture, pendant le commit** (`ValueConcurrentObserver.databaseDidCommit`, cas `nonConstantRegionRecordedFromSelection`). L'écriture du clic se fait sur le fil principal. Elle ne rend donc la main qu'une fois toute la bibliothèque relue, environ 130 ms à 81 000 photos. L'étoile, elle, attend la publication suivante de l'observation.

## Comparaison des trois pistes

Mesure `StarClickMeasureTests`, en release, écriture dans les fichiers activée. Médianes de 15 clics sur un JPEG 24 Mpx ; les autres photos sont synthétiques.

| Piste | Ce qu'elle change | Effet mesuré ou attendu à 81 102 photos | Atteint < 50 ms ? |
|---|---|---|---|
| Avant | — | 142 ms bloqué, étoile à 166 ms | non |
| 1. Une seule transaction | Regroupe la note et l'état d'écriture du fichier | Écriture activée, le clic ne fait déjà **qu'une** écriture dans le catalogue : aucun gain. Écriture non autorisée : deux écritures, gain d'environ la moitié (≈ 290 → 145 ms). Non mesurée. | non |
| 3. Relecture hors du fil principal | `trackingConstantRegion` : GRDB relit en parallèle, sur une connexion de lecture | 10 ms bloqué ; étoile à **225 ms** (elle attend toujours la relecture) | fil principal oui, étoile non |
| 3 + 2. Relecture parallèle + note enregistrée montrée tout de suite | En plus : relecture par clé de la seule photo cliquée, aussitôt affichée | **10 ms bloqué, étoile à 10 ms** | **oui** |

Choix : **3 puis 2**.
- **Piste 3** : un seul mot change. Les cinq requêtes ont une région fixe : mêmes tables et mêmes requêtes à chaque lecture.
- **Piste 2** : nécessaire, car avec la 3 seule l'étoile attend encore la relecture complète.
- **Piste 1** : sans effet quand l'écriture est activée. Écartée.
- **« Ne relire que les photos changées »** (l'autre forme de la 3) : écartée. Il faudrait une relecture incrémentale de cinq tables, bien plus de code pour un gain déjà obtenu.

## Exigences

- **FR-001** : `observeNoteSources` utilise `ValueObservation.trackingConstantRegion`. Requêtes, `removeDuplicates` et publication sur la file principale sont inchangés.
- **FR-002** : `Catalog.noteSources(forPhoto:)` lit par clé les cinq sources d'une seule photo. Le contenu est le même que l'entrée de cette photo dans `noteSources(inLibrary:)`.
- **FR-003** : Après un clic réussi sur une photo (note posée, remplacée ou retirée), `AppModel.rate` relit cette photo par clé et publie aussitôt ses cinq sources. Ce n'est pas une copie optimiste : c'est ce que le catalogue vient d'enregistrer. La relecture a lieu **après** la mise en file de l'écriture du fichier, qui voit donc le même état qu'avant la slice.
- **FR-004** : Une relecture complète commencée avant le clic ne ramène pas l'ancienne note.
  - `NoteDisplayPins` garde l'intention de Culling de la photo (`ratings`, `ratingClears`) contre un instantané qui ne la contient pas encore.
  - L'épingle tombe dès qu'un instantané publie la même intention, ou après 2 s : passé ce délai, la relecture fait foi.
  - L'état du fichier (`fileRatings`, `ratingSync`, `fileWrites`) n'est jamais épinglé. Les familles `cull_` et `src_` restent distinctes (principe IV).
  - Pourquoi un délai, et pas une protection par ordre : GRDB prend l'instantané au début de la transaction de lecture, avant d'appeler la requête. Un compteur lu dans la requête ne dit donc pas si l'instantané contient le clic ; un ordre exact demanderait une marque datée dans la base (changement de schéma).
  - Pourquoi le délai suffit : l'épingle tombe dès la relecture qui confirme le clic (150 à 250 ms à 81 000 photos). Le délai de 2 s ne sert qu'au cas rare d'une autre valeur enregistrée pour cette photo pendant ces 2 s ; elle s'affiche alors au plus 2 s plus tard, sans jamais être perdue.
- **FR-005** : Aucun autre comportement ne change. Restent comme avant : l'écriture dans le fichier, la décision posée par la première étoile (qui arrive par sa propre observation), le geste groupé et les filtres.

## Critères de réussite

- **SC-001** : À 81 102 photos, écriture activée : étoile affichée en moins de 50 ms (médiane) et fil principal bloqué moins de 50 ms par clic.
- **SC-002** : À 12 374 photos : pas plus lent qu'avant.
- **SC-003** : Tests ajoutés : `CatalogNoteSourcesTests.testOnePhotoReadMatchesItsEntryInTheLibrarySnapshot` et `testAWriteDoesNotWaitForTheLibraryReread` (profils core et fast), `NoteDisplayPinsTests` (5 tests) et `StarClickDisplayModelTests` (3 tests). Chacun échoue sous le sabotage qui lui correspond.
- **SC-004** : `./Scripts/test.sh full` vert.

## Hors périmètre

- **Le geste groupé (`rateGroup`)** : il profite de la piste 3, car il ne bloque plus le fil principal. Son étoile attend encore la relecture.
- **L'application de l'instantané sur le fil principal** : comparaisons et copies des dictionnaires, 26 à 45 ms au plus long à 81 000 photos, une fois par relecture et non plus pendant le clic. À reprendre si le défilement en souffre.
- **Les autres observations `.tracking`** (décisions, mots-clés, etc.) : elles portent sur de petites tables, ou sur des tables qu'un clic n'écrit pas.

## Principes

- **V (fil principal)** : amélioré. Seule une lecture par clé, de moins d'1 ms, s'ajoute sur le fil principal, à côté de l'écriture qui y était déjà.
- **VIII** : `AppModel.swift` passe de 5 114 à 5 136 lignes, pour le seul branchement. La règle tient dans `NoteDisplayPins.swift` (48 lignes, testée seule).
- **III, IV** : inchangés. Aucune écriture nouvelle, et aucune fusion de familles.
