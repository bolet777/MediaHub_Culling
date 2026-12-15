# Implementation Plan: Isoler la portée et la projection de la bibliothèque

**Branch**: `063-isoler-projection-bibliotheque` (répertoire documentaire ; branche git actuelle `main`) | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/063-isoler-projection-bibliotheque/spec.md`

## Summary

Créer un type sans état `LibraryProjection` (fichier `Sources/MediaHubCulling/LibraryProjection.swift`) qui calcule, à partir de valeurs, la projection de base (portée → filtres → ordre → couples), le réordonnancement d'un classement et le remappage de la sélection. `AppModel.recomputeDisplayedPhotos` construit l'entrée, appelle ces trois fonctions et applique le résultat. Les deux classements de recherche (contenu et semblables) gardent dans `AppModel` le choix de leurs identités et leurs effets (synchronisation, relance), mais délèguent le réordonnancement commun, aujourd'hui dupliqué.

## Technical Context

**Language/Version**: Swift 5, application macOS existante

**Primary Dependencies**: `CullingCore` (`Photo`, `ViewScope` en dépend, `PeriodIndex`, `FilterCriteria`, `BrowsePublication`, `SelectionTransition`, `LibraryPathOrder`) ; `CullingMedia` (`SelectionRules`, `SelectionState`). Le type n'importe ni SwiftUI ni AppKit.

**Storage**: aucun changement ; la lecture des couples dans le catalogue reste dans `AppModel`

**Testing**: XCTest. Nouveau `LibraryProjectionTests` (calcul pur, sans `AppModel`). Nouvelle caractérisation « filtre + contenu + sélection » dans `ContentSearchModelTests`. Suites existantes : `ScopeTransitionTests`, `ScopeTransitionPeriodTests`, `SelectAllTests`, `FilterBarModelTests`, `ContentSearchModelTests`, `ContentSearchGridTests`, `SimilarPhotoSearchModeTests`, `StarKeepModelTests`, `SelectionGridTests`, tests de couples.

**Stratégie de tests** (principe VI) : caractérisation d'abord, sur le code actuel ; puis extraction ; filtres ciblés ; à la clôture une compilation et une passe `full`. Aucune pause arbitraire : attentes sur état observable.

**Target Platform**: macOS 14+

**Performance Goals**: aucun gain revendiqué. Le calcul garde la même complexité (mêmes parcours, mêmes dictionnaires).

**Constraints**: sortie identique ; accès privés d'`AppModel` non élargis ; aucune API publique ; application compilable après chaque étape.

**Scale/Scope**: un fichier nouveau (~150 lignes), `recomputeDisplayedPhotos` et `publishedSelection` dans `MediaHubCullingApp.swift`, les deux fonctions de classement (`MediaHubCullingApp.swift`, `AppModel+SimilarPhotoSearch.swift`), deux fichiers de tests.

## Constitution Check

- **I. Trier et retrouver** : la grille et ses parcours restent identiques après chaque étape.
- **II. Application native** : SwiftUI/AppKit non touchés ; le type est de la logique pure de la couche application.
- **III. Originaux intacts** : aucune lecture ni écriture de fichier de photo.
- **IV. Données non confondues** : décisions et note affichée sont reçues en lecture ; aucune fusion de familles.
- **V. Interface réactive** : aucune tâche nouvelle ; le calcul reste synchrone comme aujourd'hui. La lecture des couples sur le fil principal est préexistante et notée hors périmètre.
- **VI. Essais proportionnés** : une caractérisation manquante (audit F1), des tests purs du nouveau type, suites ciblées, puis une passe complète.
- **VII. Textes visibles** : aucun.
- **VIII. Évolution progressive** : retire une responsabilité d'`AppModel` (hotspot > 800 lignes) vers un type à responsabilité unique ; supprime une duplication entre les deux classements ; aucune abstraction spéculative (pas de protocole, pas de cache).

**Gate** : PASS. Aucune exception.

## Project Structure

```text
specs/063-isoler-projection-bibliotheque/
├── spec.md, plan.md, research.md, data-model.md, quickstart.md, tasks.md
├── contracts/projection.md, contracts/facade-app.md
└── checklists/requirements.md

Sources/MediaHubCulling/
├── LibraryProjection.swift          (nouveau)
├── MediaHubCullingApp.swift         (recomputeDisplayedPhotos, classement contenu)
└── AppModel+SimilarPhotoSearch.swift (classement semblable)

Tests/MediaHubCullingTests/
├── LibraryProjectionTests.swift     (nouveau)
└── ContentSearchModelTests.swift    (caractérisation ajoutée)
```

**Structure Decision** : un type `enum LibraryProjection` à fonctions statiques, dans `MediaHubCulling` (il dépend de `ViewScope`, interne à ce module). Patron de 062/061 non applicable : ni état, ni tâche, ni observation — une fonction pure suffit.

## Design et séquencement

Détails dans [research.md](research.md) et [contracts/](contracts/).

1. **Caractériser** : ajouter « filtre + contenu + sélection » sur le code actuel ; il doit passer avant toute extraction.
2. **Introduire le calcul** : créer `LibraryProjection` avec `base`, `ranked` et `selection`, et ses tests purs. `AppModel` inchangé : compile.
3. **Brancher la base et la sélection** : `recomputeDisplayedPhotos` construit l'entrée et utilise `base` et `selection` ; `publishedSelection` disparaît.
4. **Brancher les classements** : les deux fonctions de classement calculent leurs identités et délèguent le réordonnancement à `ranked`.
5. **Clôturer** : filtres ciblés, compilation, passe complète, quickstart.

## Complexity Tracking

Aucune violation à justifier.
