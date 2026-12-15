# Data Model: Réduire le contrat et le couplage de la grille de photos

Aucun changement de stockage. Types internes à `MediaHubCulling`.

## PhotoGridSnapshot

| Champ | Type | Origine |
|---|---|---|
| `photos` | `[Photo]` | `displayedPhotos` |
| `libraryID` | `Int64` | bibliothèque affichée |
| `rootURL` | `URL?` | racine ouverte (nil : accès fermé) |
| `thumbnails` | `ThumbnailLoader` | chargeur partagé |
| `selection` | `SelectionState` | sélection complète, ou `.single(selectedID)` |
| `focusToken` | `Int` | demande de focus |
| `decisions` | `[Int64: PhotoDecision]` | absent : « Sans décision » |
| `noteKeys` | `[Int64: Int]` | -1 à vérifier, 0 sans note, 1 à 5 |
| `coupleIdentities` | `Set<Int64>` | badge « DNG + JPG » |
| `displayMode` | `LibraryDisplayMode` | vignettes ou liste |
| `showThumbnailFileNames` | `Bool` | préférence |
| `revealToken` | `Int` | demande de révélation |

Dérivé : `layoutShowsFileNames` = mode vignettes et préférence.

## GridScrollKeeper

| État | Rôle |
|---|---|
| `anchor` | dernière ancre capturée |
| `lastStable` | dernière ancre hors transition |
| `widthRestoreAnchor` | ancre figée au début d'une transition |
| `needsWidthRestore` | transition en attente (implique `suppressCapture`) |
| `suppressCapture` | gel de la capture pendant le reclamp AppKit |
| `isRestoring` | restauration en cours |
| `stabilized` | `GridLayoutSignature?` : largeur, colonnes, noms |

`GridScrollHost` (implémenté par `PhotoGridView`) : `isLaidOut`, `layoutSignature`, `readScrollAnchor()`, `restoreScroll(to:)` (ancre facultative : la remise à la largeur visible a lieu même sans ancre, comme avant).

## GridIntent

`move(GridMove)`, `decide(DecisionAction)`, `rate(PhotoRating?)`, `starClick(Int64, Int)`, `openViewer`, `compare`, `selectionGesture(SelectionGesture)`, `selectAll`, `reduceSelection`, `findSimilar(Int64)`, `dragBegan(PhotoDrag.Payload)`, `dragFinished`.

`GridInteractionOwner` : `usesModelSelection`, `selectionCount`, `photoID(at:)`, `similarPhotosMenuTitle`, `handlesCompare`, `cancelCompareMark() -> Bool?`, `dragOffer(for:)`, `perform(_:)`.

## GridCellContent

Sous-vues `tile`, `caption`, `band`, `mark` ; `photo`, `request`, chargeur, possibilité de décoder, tâche ; `role`, `grouped`, `coupleBadge`.
