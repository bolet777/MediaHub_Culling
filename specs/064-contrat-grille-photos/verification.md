# Vérification — slice 064

Base : `4be4683` (passe complète de 066 : 2 337 réussis, 81 ignorés, 0 échec).

## T001 — ligne de base (code actuel)

Filtre initial de `quickstart.md` (suites `Grid*`, sélection, étoiles, décisions, liste, menu, glissement, raccourcis, visionneuse) : 254 tests, 2 ignorés, 0 échec.

## T002-T003 — caractérisations hébergées, avant refactor

`GridHostedUpdateTests` (5 tests) : `PhotoGrid` dans un `NSHostingView`, mis à jour par des propriétés publiées.

- chemin « rien » : décision et note changées, aucune cellule recréée ni reconfigurée, pastille et bande à jour ;
- chemin « cellules » : 5 photos ajoutées, cellule gardée intacte, sélection multiple et principale conservées ;
- chemin « rechargement » : ordre inversé, sélection entière et principale reposées ;
- liste + nouvelles photos en un passage : lignes, sélection, principale à l'écran ;
- menu « Semblables » en liste après passage de 900 à 620 points : cible = ligne du clic droit, sélection inchangée.

Sur le code actuel : 5/5 réussis.

## T004-T005 — découpage pur

`PhotoGrid.swift` découpé sans changement de code ; compilation OK. Filtre : 239 tests, 0 échec.

## T006-T008 — snapshot

`PhotoGridSnapshot`, `apply(_:)` en étapes nommées (présentation, données, sélection, focus, ancre), `PhotoGrid.snapshot`. Extension de test `apply(photos:…)` qui ne fait que construire le snapshot.

Écart repéré et corrigé avant exécution : la mise à jour des pastilles et des bandes avait été placée après le rechargement complet. Elle est revenue dans la seule branche sans rechargement, comme avant.

`PhotoGridSnapshotTests` (5 tests). Filtre : 244 tests, 0 échec.

## T009-T010 — gardien de défilement

`GridScrollKeeper` + `GridScrollHost` ; la grille ne garde que les opérations AppKit. `GridScrollKeeperTests` (9 tests, hôte factice). Filtre : 253 tests, 0 échec, dont `GridAnchorTests`, `GridAnchorHostedTests`, `GridScrollTests`.

## T011-T012 — intention de la collection

`GridCollectionView` : 17 fermetures et le drapeau `usesModelSelection` remplacés par `weak var owner: GridInteractionOwner?` et `GridIntent`. `C` et Échap gardent leur comportement sans gestionnaire (`handlesCompare`, `cancelCompareMark() -> Bool?`). 7 appels directs de test migrés vers `grid.perform(.selectionGesture(…))`, assertions inchangées. Filtre + suites `Compare*` : 294 + 55 tests, 0 échec.

## T013-T014 — contenu de cellule partagé

`GridCellContent` : sous-vues, liaison, image en mémoire, chargement, annulation, remise à zéro, voile, annonce. Différences conservées (research §4). Filtre élargi à toutes les suites qui montent la grille ou ses cellules (`quickstart.md`) : 355 tests, 5 ignorés, 0 échec.

## T015 — critères

- SC-002 : `apply(_ snapshot:)` seul point d'entrée ; aucune fermeture d'action dans `GridCollectionView` (restent `windowIsMainAndActive`, garde de test, et `groupUndoManager`).
- SC-003 : `PhotoGrid.swift` 115 lignes ; `PhotoGridView.swift` 754 (justifié) ; `PhotoGridCells.swift` 485 ; `PhotoGridCellViews.swift` 418 ; `GridCollectionView.swift` 388 ; `GridScrollKeeper.swift` 170 ; `GridMetrics.swift` 98 ; `PhotoGridSnapshot.swift` 60.
- FR-010 : aucun composant extrait ne mentionne `AppModel`.

## T016 — clôture automatique

`LocalizationLiteralCeilingTests`, `LocalizationCatalogTests` : 10 tests, 0 échec.

`swift build` OK. `./Scripts/test.sh full` : 2 356 réussis, 81 ignorés, 0 échec (397 s). Base 066 : 2 337 ; +19 tests nouveaux (5 hébergés, 5 snapshot, 9 gardien).

## T017 — contrôle manuel

Réussi (auteur, 2026-12-15).

Hors slice : sur un couple JPG + DNG, l'inspecteur peut afficher des étoiles vides après un clic. Le rendu de l'inspecteur n'est pas touché par 064 ; un couple synthétique s'affiche correctement sur ce code. Piste : un membre marqué « à vérifier » rend le groupe mixte. Correctif séparé, hors de cette slice.
