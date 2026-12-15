# Data Model: Donner une frontière à la session de filtres

Aucun changement de stockage. `FilterCriteria` et son format persistant sont inchangés.

## FilterPanelModel (`@MainActor`, `ObservableObject`)

| Publié | Type | Rôle |
|---|---|---|
| `session` | `FilterPanelSession` | phase, couverture, brouillon (slice 026) |
| `focusToken` | `Int` | le panneau reprend le clavier |
| `filtersButtonFocusToken` | `Int` | « Filtres » reprend le clavier après abandon |

| Opération | Effet sur la session | Jeton |
|---|---|---|
| `open(from:)` | ouvre si absente | panneau |
| `edit(_:)`, `toggleDecision`, `setStars`, `toggleFormat`, `setKeyword` | brouillon (session ouverte seulement) | — |
| `abandon(returnFocusToButton:) -> Bool` | fin si ouverte | bouton si demandé |
| `finish() -> Bool` | fin si présente | — |
| `apply(to:) -> Bool` | remplace les quatre champs, fin | — |
| `cover(byViewerOrComparison:)` | tenir ou révéler (couverture `.hidden`) | panneau à la révélation |
| `requestSave(applied:)` | dialogue ou feuille | — |
| `resolvePrompt(_:)` | issue du dialogue | panneau sur retour |
| `sheetCouldNotOpen()`, `applyFailed()` | retour au panneau | panneau |
| `collectionSheetClosed()` | retour au panneau si tenu par la feuille | panneau |

## SortMenuPresentation

`Item { id: PresentationChoice.ID, title: String, selected: Bool }`. Entrées : proximité (si recherche de proximité active), croissant, décroissant.

## ContentSearchHeaderText

`progressSuffix(phase:)`, `coverageUnit(hasCouples:)`, `newlyAnalyzedLabel(isActive:contentSearch:)`.
