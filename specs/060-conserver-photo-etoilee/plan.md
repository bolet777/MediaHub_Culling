# Implementation Plan: Conserver une photo étoilée

**Branch**: `060-conserver-photo-etoilee` | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/060-conserver-photo-etoilee/spec.md`

## Summary

Attribuer 1 à 5 étoiles passe une photo « Sans décision » ou « À revoir » à « Conservée », dans la même transaction que la note, depuis `rate` / `rateGroup` seulement. Pas d'appel à `decide()`, donc pas d'avance ni d'écriture `digiKam:PickLabel`. L'annulation de groupe restaure notes et décisions de ce geste. Une commande de menu rattrape, après décompte, les photos sans décision dont la note connue du catalogue est de 1 à 5.

## Technical Context

**Language/Version**: Swift 5, application macOS déjà livrée

**Primary Dependencies**: CullingCore (GRDB), MediaHubCulling (AppKit / SwiftUI)

**Storage**: catalogue SQLite existant (`cull_rating`, `cull_decision`, `src_file_rating`, `src_root`). Aucune migration.

**Testing**: XCTest. `swift test --filter StarKeep` pendant le développement. Pas de mutation dans cette slice : les protections critiques sont les tests de transaction, d'annulation et d'absence d'écriture de décision dans le fichier.

**Stratégie de tests** (constitution, principe VI) : tests ciblés du geste, des quatre états, du retrait, de la note lue, du groupe mixte, de l'annulation et du rattrapage. Passe complète non exigée pour clore le code ; l'essai manuel de [quickstart.md](quickstart.md) reste distinct. Aucune mutation. Attentes asynchrones bornées par `waitUntil` déjà livré.

**Target Platform**: macOS (application MediaHub Culling)

**Project Type**: application native

**Performance Goals**: le geste reste une transaction par photo ou par groupe, comme la notation actuelle. Le rattrapage est une lecture puis une écriture explicites, pas un parcours au défilement.

**Constraints**: pas de `decide()` ; pas de `schedulePickWrites` ; pas d'autorisation nouvelle ; pas de modification des notes lors du rattrapage ; revérification dans la transaction d'écriture ; rien au démarrage.

**Scale/Scope**: toutes les bibliothèques visibles au moment de la commande. Le geste ne vise que les photos déjà ciblées.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- **I. Trier avant l'analyse** : la règle aide le tri manuel. Elle ne lance pas d'analyse.
- **III. Originaux intacts** : la décision automatique n'écrit pas dans les dossiers de photos. L'écriture de note déjà autorisée sur le geste de notation n'est pas élargie.
- **IV. Données non confondues** : une lecture, une actualisation et l'ouverture n'écrasent pas une décision. Le rattrapage ne touche que l'absence de décision, après confirmation, et relit les critères. Une note de fichier n'est pas réécrite.
- **V. Interface réactive** : pas de file d'écriture de décision, donc pas de panneau d'autorisation.
- **VI. Essais proportionnés** : catalogues temporaires. L'essai manuel est décrit à part.
- **VII. Textes** : les libellés nouveaux passent par le catalogue fr/en.

Aucune exception constitutionnelle. Après conception : les mêmes portes tiennent. `cull_pick_sync` n'est pas mis à jour par cette slice ; la lecture ultérieure suit les règles déjà livrées, qui ne retirent pas une décision lorsque le champ est absent.

## Project Structure

### Documentation (this feature)

```text
specs/060-conserver-photo-etoilee/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── notation.md
│   └── rattrapage.md
├── checklists/requirements.md
└── tasks.md
```

### Source Code (repository root)

```text
Sources/CullingCore/StarKeep.swift
Sources/CullingCore/CatalogStarKeep.swift
Sources/MediaHubCulling/StarKeepCatchUp.swift
Sources/MediaHubCulling/MediaHubCullingApp.swift
Sources/MediaHubCulling/GroupActionPanel.swift
Sources/MediaHubCulling/Resources/Localizable.xcstrings
Tests/CullingCoreTests/StarKeepCatalogTests.swift
Tests/MediaHubCullingTests/StarKeepModelTests.swift
```

## Design

`StarKeepRule` est pur : `keeps` pour le geste, `knownStars` pour le rattrapage. `Catalog.assignStars` et `assignStars` de groupe enveloppent `applyRating` puis, si la règle le dit, `applyDecision(.keep)`. `restoreStarGesture` remet les deux. `starKeepCatchUpCounts` et `applyStarKeepCatchUp` partagent le même filtre SQL puis Swift, le second dans la transaction d'écriture.

`rate` appelle `assignStars` seulement pour 1 à 5. `rateGroup` de même. Le chemin `nil` reste `setRating` / `clearRatings`. L'annulation de groupe transporte `decisions` en plus des notes.
