# Implementation Plan: Donner une frontière à la session de filtres

**Branch**: `065-session-filtres` (répertoire documentaire ; branche git `main`) | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

Créer `FilterPanelModel` (sous-modèle observé) qui héberge `FilterPanelSession` et les deux jetons de focus ; `AppModel` garde les gardes et les effets, relaie les changements et expose la même façade. Le panneau, le voile, la superposition et le bouton « Filtres » lisent leur état de session dans le sous-modèle. L'extension d'`AppModel` de `FilterBar.swift` est remplacée par des constructeurs purs (`SortMenuPresentation`, `ContentSearchHeaderText`) et une façade d'une ligne par propriété.

## Technical Context

**Language/Version**: Swift 5, macOS 14+

**Primary Dependencies**: SwiftUI (vues), Combine (relais), `CullingCore` (`FilterCriteria`).

**Storage**: aucun changement

**Testing**: XCTest. Suites existantes : `FilterPanelSessionTests`, `FilterBarModelTests`, `FilterBarLayoutTests`, `FilterPanelInteractionTests`, `FilterCriteriaTests`, `ContentSearchHeaderLayoutTests`, `ContentSearchModelTests`, `ContentSearchModeTests`, `ContentSearchStatusLineLayoutTests`, `SemanticPauseResumeTests`, `SimilarPhotoSearchModeTests`, `LibraryPresentationModelTests`, `SmartCollection*`, `ViewerLayoutTests`, `SelectAllTests`. Nouveaux : `FilterPanelModelTests`, `FilterHeaderPresentationTests`, `FilterSessionFlowTests`.

**Stratégie de tests** (principe VI) : ligne de base ; parcours bout en bout (`FilterSessionFlowTests`) écrit et vert **avant** le refactor ; suites ciblées après chaque étape ; une passe complète à la clôture.

**Constraints**: aucun changement visible ; aucun texte ni clé nouveaux ; `FilterCriteria` intact.

**Scale/Scope**: 3 fichiers source nouveaux (`FilterPanelModel.swift`, `FilterHeaderPresentation.swift`, `AppModel+FilterHeader.swift`), `FilterBar.swift`, `MediaHubCullingApp.swift`, 3 fichiers de tests.

## Constitution Check

- **I.** Filtres identiques après chaque étape.
- **II.** SwiftUI garde la structure ; les vues transmettent des intentions.
- **III.** Aucune écriture de fichier.
- **IV.** Critères appliqués et brouillon restent distincts ; aucune famille de données touchée.
- **V.** Aucun travail lourd ; la résolution du mot-clé reste où elle est.
- **VI.** Caractérisation bout en bout d'abord ; suites conservées ; une passe complète.
- **VII.** Aucun texte nouveau ; les libellés existants sont réutilisés.
- **VIII.** Une responsabilité sort d'`AppModel` (session du panneau) ; `FilterBar.swift` perd sa logique d'`AppModel`.

**Gate** : PASS.

## Project Structure

```text
Sources/MediaHubCulling/
├── FilterPanelModel.swift          (nouveau)
├── FilterHeaderPresentation.swift  (nouveau)
├── AppModel+FilterHeader.swift     (nouveau : façade d'une ligne par propriété)
├── FilterBar.swift
└── MediaHubCullingApp.swift

Tests/MediaHubCullingTests/
├── FilterPanelModelTests.swift          (nouveau)
├── FilterHeaderPresentationTests.swift  (nouveau)
└── FilterSessionFlowTests.swift         (nouveau)
```

## Design et séquencement

1. Ligne de base des suites ciblées.
2. `FilterSessionFlowTests` sur le code actuel ; vert.
3. `FilterPanelModel` + tests purs ; compile seul.
4. `AppModel` délègue la session au sous-modèle ; façade et relais ; suites ciblées.
5. Vues du panneau branchées sur le sous-modèle.
6. Constructeurs de l'en-tête ; extension retirée de `FilterBar.swift` ; tests purs.
7. Plafonds de localisation, suites ciblées, passe complète.

## Risques

| Risque | Garde |
|---|---|
| Vue non rafraîchie après déplacement d'un `@Published` | relais `objectWillChange` ; `FilterPanelInteractionTests`, `FilterBarLayoutTests` |
| Jeton de focus incrémenté à un autre moment | tableau de research §2 ; `FilterPanelSessionTests`, parcours bout en bout |
| `releaseKeywordList` appelé sans fin de session | opérations qui renvoient `Bool` |
| Valeur accessible du menu Trier changée | règle reprise telle quelle ; test pur |
