# Contrat : LibraryProjection

Type interne au module `MediaHubCulling`, sans état, sans effet.

```swift
enum LibraryProjection {
    struct Input { /* voir data-model.md */ }
    struct Base { let entries: [BrowseEntry]; let photos: [Photo]; let resultFileCount: Int }

    static func base(_ input: Input) -> Base
    static func ranked(
        _ entries: [BrowseEntry], order: [Int64],
        pathSort: ContentSearchSessionSortOrder?, photos: [Photo]
    ) -> (entries: [BrowseEntry], photos: [Photo])
    static func selection(
        current: SelectionState, viewChanged: Bool,
        previous: [BrowseEntry], next: [BrowseEntry], displayed: [Int64]
    ) -> SelectionState
}
```

## Garanties

- Mêmes entrées → même sortie. Aucune lecture de catalogue, de fichier, de vue ou de contrôleur.
- `base` : une seule portée ; filtres dans la portée ; `resultFileCount` compté avant couples ; ordre inversé si descendant ; couples par `BrowsePublication`.
- `ranked` : conserve l'ordre de `order` ; ignore les identités absentes ; tri de session par `LibraryPathOrder` si `pathAscending`/`pathDescending`.
- `selection` : identique à l'ancienne `publishedSelection`.

## Interdits

- Pas de dépendance à `AppModel`, `Catalog`, `ContentSearchController`, `SimilarPhotoSearchController`.
- Pas de cache, pas de tâche, pas de publication.
