# Implementation Plan : Tri et modes d'affichage

**Branch**: `034-sort-display-modes` (répertoire de la spécification ; aucune branche git créée) | **Date**: 2026-12-06 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/034-sort-display-modes/spec.md`

**Statut** : spécifié et planifié le 2026-12-06. Pas d'implémentation.

## Summary

Ajouter **Trier** et **Affichage** à droite de **Filtres**, dans l'en-tête compact de la slice 026. Le sens croissant est la séquence déjà produite par `ORDER BY rel_path COLLATE NOCASE, rel_path`. Le sens décroissant est l'inverse exact de cette séquence, appliqué à `displayedPhotos` après le périmètre, la recherche et les filtres. Le mode liste est une seconde présentation du même `NSCollectionView` : une colonne, des lignes compactes, les mêmes vignettes, la même sélection, le même glisser-déposer. Les deux choix sont des préférences `UserDefaults` de l'application, communes à toutes les bibliothèques, absentes du catalogue.

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14.

**Primary Dependencies** : SwiftUI pour les boutons et les menus de l'en-tête ; AppKit (`NSCollectionView`) pour la grille, la liste, le clavier, la sélection et le glisser-déposer. Modules existants `CullingCore` et `MediaHubCulling`. Aucune dépendance nouvelle.

**Storage** : deux préférences d'interface dans le `UserDefaults` déjà injecté dans `AppModel`. Aucune table, aucune migration. Le catalogue, les originaux et les sidecars ne changent pas.

**Testing** : XCTest. Données synthétiques et catalogue temporaire seulement (constitution VI). Tests ciblés pendant le travail ; une passe `swift test` et un `swift build` à la fin. Pas de campagne de mutations : la slice n'écrit ni décision, ni original, ni transaction de catalogue.

**Stratégie de tests** (constitution, principe VI) : comparer des chemins et l'inverse exact ; un modèle avec recherche et filtres ; la sélection et la photo principale ; ⌘A, la plage et les flèches ; le glisser-déposer depuis la liste ; un résultat vide ; un ordre sur au moins 20 000 chemins sans décodage ; la fenêtre minimale. L'essai manuel de [quickstart.md](quickstart.md) reste distinct. Le test de la slice 026 qui interdit les libellés « Trier » et « Affichage » change parce que la règle change : le remplacement est consigné dans la vérification, il n'est pas un assouplissement silencieux.

**Target Platform** : macOS 14+, application sandboxée.

**Project Type** : application de bureau native.

**Performance Goals** : inverser le résultat déjà en mémoire, sans nouvelle découverte. Passer en liste ne décode pas toutes les photos : mêmes `ThumbnailRequest` (donc la même clé de cache, `maxPixel` 512 du chargeur), mêmes budgets (256 Mio décodés, 1 Gio disque), annulation dans `didEndDisplaying`.

**Constraints** : `Scripts/run-app.sh` et `Scripts/install-app.sh` inchangés. `Theme.swift` inchangé : les couleurs existantes suffisent. Pas d'installation dans `/Applications`. Pas de bibliothèque personnelle dans les tests.

**Scale/Scope** : l'en-tête, l'ordre de `displayedPhotos`, et deux dispositions de la collection déjà virtualisée. Les bibliothèques déjà tenues en mémoire par la slice 012 restent le cadre. Cette slice ne change pas la découverte.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Verdict |
|---|---|
| I. Trier et retrouver | **Conforme** : le sens et la liste sont un parcours visible, essayable sans analyse. |
| II. Application native | **Conforme** : SwiftUI pour l'en-tête, AppKit pour la grille, la liste et le clavier. Aucune dépendance vers MediaHub, Timeline ou Facet. |
| III. Originaux intacts | **Conforme** : aucun fichier de photo n'est écrit. Le glisser-déposer reste celui de la slice 027. |
| IV. Données non confondues | **Conforme** : les préférences ne sont pas des décisions, des notes ni des collections. Aucune table nouvelle. |
| V. Interface réactive | **Conforme** : l'inversion et le changement de disposition restent sur le fil d'interface, sur des données déjà là. Les vignettes restent hors de ce fil, annulables. |
| VI. Essais proportionnés | **Conforme** : tests ciblés sur l'ordre, la sélection et la liste ; une passe complète en fin de slice ; pas de mutation ; essai manuel séparé. |

Re-contrôle après [research.md](research.md), [data-model.md](data-model.md) et [contracts/](contracts/) : **inchangé**. Aucun principe n'est écarté.

## Project Structure

### Documentation (this feature)

```text
specs/034-sort-display-modes/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── contracts/ordre.md
├── contracts/affichage.md
├── quickstart.md
├── tasks.md
├── checklists/requirements.md
└── verification.md          # à rédiger à la clôture, pas dans cette commande
```

### Source Code

```text
Sources/CullingCore/
└── LibraryPresentation.swift          # NOUVEAU : sens, mode, comparaison, normalisation des préférences

Sources/MediaHubCulling/
├── MediaHubCullingApp.swift           # MODIFIÉ : lecture et écriture des préférences, ordre de displayedPhotos
├── FilterBar.swift                    # MODIFIÉ : boutons et menus, à droite de Filtres
├── LibraryWindow.swift                # MODIFIÉ : le commentaire d'en-tête qui interdit encore les deux boutons
└── PhotoGrid.swift                    # MODIFIÉ : disposition liste, lignes, révélation de la photo principale

Tests/CullingCoreTests/
└── LibraryOrderTests.swift            # NOUVEAU : comparaison, inverse, préférences illisibles, 20 000 chemins

Tests/MediaHubCullingTests/
├── LibraryPresentationModelTests.swift # NOUVEAU : recherche, filtres, sélection, relance, périmètres
├── LibraryListTests.swift             # NOUVEAU : liste, ⌘A, plage, flèches, glisser, vide, décodage borné
└── FilterBarLayoutTests.swift         # MODIFIÉ : les deux boutons existent ; l'interdiction de la 026 est remplacée
```

**Structure Decision** : une valeur pure dans `CullingCore`, branchée à un seul endroit (`recomputeDisplayedPhotos`). La liste ne crée pas une seconde grille : `PhotoGridView` garde la sélection, le clavier, le glisser-déposer et l'annulation des vignettes.

## Complexity Tracking

Aucune exception à la constitution.
