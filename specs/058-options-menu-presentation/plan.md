# Plan : Options du menu Présentation (058)

## Résumé

Deux booléens d'application dans `LibraryPresentation.swift`, lus/écrits par `AppModel`, exposés comme `Toggle` dans `CommandGroup(after: .toolbar)` de `MediaHubCullingApp.swift`. `LibraryWindow` affiche l'inspecteur selon `keepInspectorVisible` (`PhotoPreview` vide sans sélection). `PhotoGrid` / `GridMetrics` / `NoteCellView` retirent la bande de nom sans toucher à l'image ni à la bande d'étoiles ; transition d'ancrage comme un changement de disposition (055). `GridMetrics.layoutShowsFileNames(mode:preference:)` : en Liste, le réglage est mémorisé seulement ; invalidation et ancrage suivent l'effet réel sur la disposition courante.

## Fichiers

| Fichier | Rôle |
|---------|------|
| `Sources/CullingCore/LibraryPresentation.swift` | Clés, lecture bool (absent → défaut) |
| `Sources/MediaHubCulling/MediaHubCullingApp.swift` | État, setters, menu Présentation |
| `Sources/MediaHubCulling/LibraryWindow.swift` | Volet conditionnel |
| `Sources/MediaHubCulling/PhotoGrid.swift` | Métriques, layout, ancrage hauteur |
| `Sources/MediaHubCulling/AppShellText.swift` + catalogue | Libellés menu |
| `Tests/MediaHubCullingTests/LibraryPresentationOptionsTests.swift` | Modèle et défauts |
| `Tests/MediaHubCullingTests/GridKeyboardTests.swift` | Hauteur sans noms |

## Risques

- Confondre `selectedPhoto != nil` avec l'affichage du volet → préférence `keepInspectorVisible` seule pilote la colonne.
- Saut de défilement au masquage des noms → réutiliser le pipeline `widthRestoreAnchor` / `recordStabilizedLayout`.