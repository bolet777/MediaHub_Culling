# Contrat : état et actions de la zone décision/note

```swift
struct DecisionPanelState: Equatable { /* data-model.md */ }
struct DecisionPanelActions { /* data-model.md */ }

extension DecisionPanelState {
    static func single(...) -> DecisionPanelState   // faits d'une photo seule
    static func group(...) -> DecisionPanelState    // faits d'un groupe ou d'un couple
}

struct DecisionCommandBar: View {
    var state: DecisionPanelState
    var actions: DecisionPanelActions
}
```

## Garanties

- Builders purs : mêmes faits → même état ; aucune lecture de fichier, de catalogue, d'`AppModel` ou de vue.
- La vue ne calcule aucune règle de décision, de note ou d'écriture ; elle rend l'état et appelle les actions.
- Libellés, identifiants d'accessibilité et marqueurs de mise en page inchangés.

## Retiré du contrat

`showsFileWrite`, `fileRestore`, `fileGrantTitle`, `fileGrant`, `compactRating`, `storage`, `showWriteButton`, `showRestoreButton`, `showGrantButton`, `clearHighlighted`, `releaseEnabled`, `release`, `noteDifference`, `resolveWriteEnabled`, `fileWrite` : ils ne servaient qu'à du code d'affichage jamais atteint (`research.md` §2).
