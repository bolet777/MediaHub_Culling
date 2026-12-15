# Contrat interne : session de filtres

## Sous-modèle

```swift
@MainActor final class FilterPanelModel: ObservableObject {
    @Published private(set) var session: FilterPanelSession
    @Published private(set) var focusToken: Int
    @Published private(set) var filtersButtonFocusToken: Int
}
```

Il ne lit ni catalogue, ni fichier, ni `AppModel`. Il n'écrit jamais `FilterCriteria` appliqués autrement que par `apply(to:)`, sur une copie que `AppModel` publie.

## AppModel (façade inchangée)

- `filterPanel`, `isFilterPanelOpen`, `isFilterSavePromptPresented`, `filterPanelFocusToken`, `filtersButtonFocusToken` : lecture du sous-modèle.
- `openFilterPanel`, `toggleFilterPanel`, `abandonFilterDraft`, `editFilterDraft`, `toggleDraftDecision`, `setDraftStars`, `toggleDraftFormat`, `setDraftKeyword`, `applyFilterDraft`, `requestSavingSmartCollection`, `resolveFilterSavePrompt` : gardes et effets dans `AppModel`, session dans le sous-modèle.
- `filterPanelModel` : le sous-modèle, observé par les vues du panneau.
- Les changements du sous-modèle sont relayés à `objectWillChange` d'`AppModel`.

## Vues

| Vue | Observe | Lit dans le sous-modèle |
|---|---|---|
| `FilterPanelOverlay` | sous-modèle | ouverture |
| `FilterPanelView` | sous-modèle + `AppModel` (formats, mots-clés, enregistrement) | brouillon, jeton |
| `FilterVeil` | — | commande d'abandon via `AppModel` |
| `FiltersButton` | sous-modèle + `AppModel` | ouverture, jeton du bouton |

## En-tête

```swift
enum SortMenuPresentation {
    static func items(proximityActive: Bool, sessionSort: ContentSearchSessionSortOrder?,
                      sortDirection: LibrarySortDirection) -> [Item]
    static func accessibilityValue(proximityActive: Bool, sessionSort: ContentSearchSessionSortOrder?,
                                   sortDirection: LibrarySortDirection) -> String
}
enum ContentSearchHeaderText { … }
```
