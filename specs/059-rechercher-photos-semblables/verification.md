# Vérification — slice 059

## Référence avant implémentation

- Commande : `swift test --filter 'ContentRanking|ExactScan|ContentSearchController'`
- Résultat : succès, 22 tests XCTest sélectionnés, 0 échec.
- Journal : `.build/slice059-baseline.log`.

## Vérifications automatisées ciblées

- Le classement synthétique conserve le défaut texte à 200 et applique la
  coupe image à 30 sans changer l’ordre exact des 30 premiers résultats.
- `ExactScanTests` couvre l’ordre scalaire de référence et le départage stable.
- Les tests existants `ContentRankingStalenessTests` et
  `ContentRankingCoupleTests` couvrent les liaisons périmées, bibliothèques
  masquées, photos absentes, JPEG+DNG groupés et DNG séparés.
- `SimilarPhotoSearchControllerTests` couvre génération la plus récente,
  retrait avant publication, référence figée, zéro candidate, référence sans
  vecteur et plafond 30.
- `SimilarPhotoSearchModeTests` couvre exclusion de la référence, filtres,
  remplacement texte/photo, « Tout effacer » et zéro appel au tokenizer ou à
  l’encodeur texte.
- `PhotoGridContextMenuTests` prouve que le clic droit transmet la cellule
  cliquée sans lire ni modifier la sélection.
- `SimilarPhotoSearchTextTests` couvre français, anglais, nombres via
  `AppLocale`, nom accessible complet et absence de score/vocabulaire de
  jugement.
- Le test de non-écriture compare fichiers et nombres de lignes `src_*`,
  `cull_*` et `ai_*` avant/après la recherche.

Commandes ciblées finales :

- `swift test --filter SimilarPhoto` : succès, 22 tests XCTest, 0 échec.
- `swift test --filter PhotoGridContextMenu` : succès, 2 tests, 0 échec.
- `swift test --filter 'ContentRanking|ExactScan'` : succès, 17 tests, 0 échec.

## Architecture inchangée

- Aucun changement à `Package.swift`.
- Aucun changement aux déclarations de schéma ou aux migrations.
- Aucun nouvel index, aucune dépendance et aucune migration.
- Le corpus `SemanticSearchCorpus`, son cache et `ContentRanking` sont
  réutilisés.

## Passe complète

`./Scripts/test.sh full` a été exécuté une fois. La passe a signalé dix
échecs : les nouveaux fichiers manquaient au cliquet de littéraux
localisés (corrigé et retesté : 2/2), plus neuf échecs historiques dans
`SemanticIndexerParallelTests`, les tests de géométrie
`ContentSearchHeaderLayoutTests`, `ContentSearchStatusLineLayoutTests`,
`FilterBarLayoutTests`, `ManualCollectionLayoutTests`, `PeopleLayoutTests`
et `NotesWriteActivationTests`. Relancés isolément, les quatre tests
`SemanticIndexerParallelTests` et les dix `NotesWriteActivationTests`
passent ; les sept assertions de géométrie historiques restent en échec
dans l’environnement courant, sans état 059 actif. Aucun échec ciblé 059
n’est apparu.

Après correction : les 22 tests `SimilarPhoto` passent, sans échec, et
`swift build` passe.

## Essai graphique

Non réalisé par l’agent. Suivre `quickstart.md` sur quelques variantes d’une
même scène puis quelques sujets différents. Juger d’abord l’utilité des
premiers résultats ; ne proposer des réglages qu’après cet essai.

## Limites non encore vérifiées

- Ressenti d’utilité et ordre visuel sur une vraie photothèque.
- Disposition finale dans une fenêtre réelle étroite.
- Essai graphique `quickstart.md` (T054) non consigné ici.

## Clôture et freeze (2026-12-14)

Implémentation gelée et commitée sur demande. Réserves inchangées : essai
`quickstart.md`, utilité visuelle sur vraie bibliothèque, et sept assertions
de géométrie historiques encore en échec dans `./Scripts/test.sh full` hors
session 059. Aucun nouvel index, dépendance ni migration ; 22 tests
`SimilarPhoto` verts au freeze.
