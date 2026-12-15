# Contrat interne : grille de photos

## Pont SwiftUI → grille

```swift
struct PhotoGrid: NSViewRepresentable   // paramètres inchangés pour LibraryWindow
var snapshot: PhotoGridSnapshot         // construit depuis ses propriétés
func updateNSView(...)                  // pose les fermetures, puis nsView.apply(snapshot)
```

## Grille

```swift
func apply(_ snapshot: PhotoGridSnapshot)
```

Étapes, dans cet ordre (inchangé) :

1. présentation : racine, mode, noms ; transition de largeur si l'effet des noms change ;
2. décisions, notes, couples (avant tout rechargement) ;
3. données : rechargement si bibliothèque ou mode changent, sinon `GridUpdatePlan` ; pastilles et bandes des cellules visibles ;
4. sélection : `reflect(selection, reveal: true)`, puis révélation si le jeton change ;
5. focus si le jeton change ;
6. photos visibles, puis règlement de l'ancre.

## Collection → propriétaire

```swift
@MainActor protocol GridInteractionOwner: AnyObject {
    var usesModelSelection: Bool { get }
    var selectionCount: Int { get }
    func photoID(at path: IndexPath) -> Int64?
    var similarPhotosMenuTitle: String? { get }
    var handlesCompare: Bool { get }
    func cancelCompareMark() -> Bool?
    func dragOffer(for photoID: Int64) -> PhotoDrag.Payload?
    func perform(_ intent: GridIntent)
}
```

La collection garde : lecture des événements, garde `DecisionShortcut`, `windowIsMainAndActive`, `groupUndoManager`, suivi du glissement.

## Gardien ↔ grille

```swift
@MainActor protocol GridScrollHost: AnyObject {
    var isLaidOut: Bool { get }
    var layoutSignature: GridLayoutSignature { get }
    func readScrollAnchor() -> GridScrollAnchor?
    func restoreScroll(to anchor: GridScrollAnchor?)
}
```

Le gardien décide quand capturer, figer, restaurer ou abandonner ; la grille exécute les opérations AppKit.

## Cellules

`GridPhotoCell` inchangé pour la grille. `PhotoItem` et `PhotoListItem` composent `GridCellContent`.
