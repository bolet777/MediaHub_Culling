# Implementation Plan: Réduire le contrat et le couplage de la grille de photos

**Branch**: `064-contrat-grille-photos` (répertoire documentaire ; branche git `main`) | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

`PhotoGridView.apply` reçoit un `PhotoGridSnapshot` construit par le pont `PhotoGrid`. L'état d'ancrage du défilement passe dans `GridScrollKeeper`, derrière `GridScrollHost`. `GridCollectionView` adresse une `GridIntent` à un `GridInteractionOwner` au lieu de 17 fermetures. `PhotoItem` et `PhotoListItem` partagent `GridCellContent`. `PhotoGrid.swift` est découpé avec ces extractions.

## Technical Context

**Language/Version**: Swift 5, macOS 14+

**Primary Dependencies**: AppKit (`NSCollectionView`), SwiftUI pour le pont ; `CullingCore`, `CullingMedia` (`GridUpdatePlan`, `ThumbnailLoader`).

**Storage**: aucun changement

**Testing**: XCTest. Suites existantes : `GridKeyboardTests`, `GridScrollTests`, `GridAnchorTests`, `GridAnchorHostedTests`, `GridUpdatePathsTests`, `GridUpdatePlanTests`, `GridReloadCharacterizationTests`, `SelectionGridTests`, `DecisionGridTests`, `StarGridTests`, `LibraryListTests`, `PhotoGridContextMenuTests`, `PhotoDragGridTests`, `DecisionShortcutTests`, `RatingShortcutTests`, `SelectAllTests`, et grilles par portée (`PeriodGridTests`, `PeopleGridTests`, `KeywordGridTests`, `ManualCollectionGridTests`, `ContentSearchGridTests`, `LibraryPresentationGridTests`, `LibraryPresentationOptionsTests`). Nouveaux : `PhotoGridSnapshotTests`, `GridScrollKeeperTests`, `GridHostedUpdateTests`.

**Stratégie de tests** (principe VI) : ligne de base des suites ciblées ; caractérisations hébergées ajoutées et vertes **avant** le refactor ; suites ciblées après chaque étape ; une passe complète à la clôture.

**Constraints**: aucun changement visuel ; aucun diff nouveau ; aucun cache changé ; aucun texte nouveau ; aucune pause arbitraire ajoutée dans les tests au-delà du patron de pompe existant.

**Scale/Scope**: 7 fichiers source nouveaux, `PhotoGrid.swift` réduit, 3 fichiers de tests nouveaux, une extension de test, ajustement de 7 appels directs aux fermetures de la collection dans 3 suites.

## Constitution Check

- **I.** Grille identique après chaque étape.
- **II.** AppKit garde la grille, le clavier et le défilement ; le pont SwiftUI ne fait que construire une valeur.
- **III.** Aucune écriture.
- **IV.** Décisions et notes restent des familles distinctes dans le snapshot.
- **V.** Aucun travail lourd déplacé ; le chargement des miniatures reste asynchrone et annulable.
- **VI.** Caractérisations hébergées d'abord ; suites conservées ; une passe complète.
- **VII.** Aucun texte nouveau ; les libellés restent dans `PhotoGridChrome` et `L10n`.
- **VIII.** `PhotoGrid.swift` (2 347 lignes) est le plus gros hotspot de l'interface ; il est découpé avec des extractions réelles. `PhotoGridView.swift` reste au-dessus de 500 lignes (justification en SC-003).

**Gate** : PASS.

## Project Structure

```text
Sources/MediaHubCulling/
├── PhotoGrid.swift              (pont)
├── PhotoGridView.swift          (nouveau : vue AppKit, déplacée)
├── PhotoGridSnapshot.swift      (nouveau)
├── GridScrollKeeper.swift       (nouveau : ancre, restauration, gardien)
├── GridMetrics.swift            (nouveau : métriques, déplacement)
├── GridCollectionView.swift     (nouveau : événements, intention)
├── PhotoGridCells.swift         (nouveau : contenu partagé, deux cellules)
└── PhotoGridCellViews.swift     (nouveau : tuile, bande, pastille, nom)

Tests/MediaHubCullingTests/
├── PhotoGridSnapshotTests.swift     (nouveau)
├── GridScrollKeeperTests.swift      (nouveau)
├── GridHostedUpdateTests.swift      (nouveau)
└── PhotoGridTestSupport.swift       (nouveau : apply(photos:…) → snapshot)
```

## Design et séquencement

1. Ligne de base des suites ciblées.
2. Caractérisations hébergées (`GridHostedUpdateTests`) sur le code actuel ; vertes.
3. Découpage pur des fichiers (aucun changement de code) ; compile ; suites ciblées.
4. Snapshot : type, `apply(_:)` par étapes, pont, extension de test ; tests purs.
5. Gardien de défilement ; tests ciblés de l'ancre.
6. Intention de la collection ; ajustement des 7 appels directs.
7. Contenu de cellule partagé.
8. Suites ciblées, plafonds de localisation, passe complète.

Chaque étape compile et garde les suites ciblées vertes avant la suivante.

## Risques

| Risque | Garde |
|---|---|
| Ordre `resizeSubviews` → `layout` → `apply` changé | appels du gardien aux mêmes points ; `GridAnchor*`, `GridScrollTests` |
| Capture gelée après une transition | `abandonIfNothingToRestore` conservé ; test du gardien |
| Touche `C`/Échap prise sans gestionnaire | `handlesCompare`, `cancelCompareMark() -> Bool?` ; `DecisionShortcutTests` |
| Vignette rechargée sur décision/note | `DecisionGridTests`, `StarGridTests`, test hébergé |
| Différence vignette/liste effacée | différences listées en research §4 ; `LibraryListTests` |
