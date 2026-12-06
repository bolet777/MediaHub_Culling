# Implementation Plan : Zoom par pincement dans la vue agrandie

**Branch**: `033-viewer-pinch-zoom` | **Date**: 2026-12-06 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/033-viewer-pinch-zoom/spec.md`

**Statut** : **close le 2026-12-06** ; validation manuelle de l'utilisateur ; [verification.md](verification.md).

## Summary

Étendre la vue agrandie (slice 009) avec un facteur `displayZoom` continu entre le niveau **ajusté** et **100 %**, piloté par le pincement trackpad (`magnify`) et par **⌘ + défilement** pour souris et Magic Mouse. La conservation du point observé et les bornes passent par de nouvelles fonctions pures dans `ViewerGeometry`, branchées depuis `ViewerCanvasView` et `ViewerController`, sans toucher à la grille ni aux scripts de lancement.

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14.

**Primary Dependencies** : AppKit (`NSEvent`, `NSView`), modules existants `CullingMedia` (`ViewerGeometry`) et `MediaHubCulling` (`ViewerCanvas`, `ViewerController`, `PhotoViewer`).

**Storage** : aucune ; pas de migration catalogue.

**Testing** : XCTest — extensions de `ViewerGeometryTests`, `ViewerControllerTests`, `ViewerLayoutTests` ; données synthétiques uniquement (constitution VI). Passe complète `swift test` + `swift build` à la fin de l’implémentation.

**Stratégie de tests** (constitution, principe VI) : tests **ciblés** sur ancrage, bornes min/max, séparation scroll / ⌘-zoom, cohérence Z et changement de photo ; **pas** de mutation systématique ; essais graphiques selon [quickstart.md](quickstart.md), distincts des tests automatisés.

**Target Platform** : macOS 14+, application sandboxée.

**Performance Goals** : le geste ne déclenche pas de re-décodage par événement ; chargement pleine résolution inchangé (déclenché au franchissement du seuil 100 %).

**Constraints** : originaux et catalogue intacts ; `Scripts/run-app.sh` et `Scripts/install-app.sh` **inchangés** ; comparaison 010 hors périmètre ; vignettes inchangées.

**Scale/Scope** : un contrôleur de vue agrandie, une vue canvas AppKit, géométrie partagée.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver | **Conforme** : amélioration de l’examen en grand, usage essayable. |
| II. Application native | **Conforme** : AppKit pour gestes et zoom ; pas de dépendance nouvelle. |
| III. Originaux intacts | **Conforme** : affichage seulement. |
| IV. Données non confondues | **Conforme** : aucun état persisté. |
| V. Interface réactive | **Conforme** : géométrie légère par événement ; chargement full asynchrone existant. |
| VI. Essais proportionnés | **Conforme** : tests purs + simulations de deltas ; quickstart manuel séparé. |

Re-contrôle après conception (data-model, contrats) : **inchangé**.

## Project Structure

### Documentation (this feature)

```text
specs/033-viewer-pinch-zoom/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── contracts/gestes-zoom.md
├── quickstart.md
├── tasks.md
├── checklists/requirements.md
└── verification.md          # à rédiger à la clôture
```

### Source Code

```text
Sources/CullingMedia/
└── ViewerGeometry.swift       # MODIFIÉ : ancrage zoom arbitraire, bornes, delta magnification

Sources/MediaHubCulling/
├── ViewerController.swift     # MODIFIÉ : displayZoom, sync isActualRequested / full
├── ViewerCanvas.swift         # MODIFIÉ : magnify, scrollWheel + ⌘, dessin à displayZoom
├── ViewerText.swift           # MODIFIÉ si libellés intermédiaires
└── PhotoViewer.swift          # MODIFIÉ si branchement contrôleur (minimal)

Tests/CullingMediaTests/
└── ViewerGeometryTests.swift  # MODIFIÉ : IZ1, ancrage

Tests/MediaHubCullingTests/
├── ViewerControllerTests.swift # MODIFIÉ : seuil 100 %, reset photo
└── ViewerLayoutTests.swift   # MODIFIÉ : scroll vs ⌘-zoom simulés si possible
```

`PhotoGrid`, `ThumbnailLoader`, comparaison : **hors périmètre**.

## Phases d’implémentation (résumé)

1. **Géométrie** : fonctions pures + tests (bloquant).
2. **Contrôleur** : état `displayZoom` et déclenchement pleine résolution.
3. **Canvas** : `magnify(with:)` et branche `scrollWheel` avec ⌘.
4. **Non-régression** : Z, navigation, états d’échec, libellés.
5. **Clôture** : quickstart, `verification.md`, passe `swift test`, **sans** commit ni install sauf demande.

## Complexity Tracking

Aucune dérogation à la constitution.