# Modèle : ancre de défilement de la grille

## `GridScrollAnchor`

Ancre immuable décrivant ce que la personne regardait **après** le dernier défilement stabilisé.

| Variante | Champs | Quand capturée |
|----------|--------|----------------|
| `primaryCentered` | `itemIndex: Int` | Photo principale entièrement dans la zone visible |
| `topRow` | `itemIndex: Int`, `offsetInRow: CGFloat` | Sinon (pas de principale, ou principale non entièrement visible) |

`offsetInRow` = `visibleRect.minY - itemFrame.minY` (coordonnées collection).

## État dans `PhotoGridView` (volatile)

| Champ | Rôle |
|-------|------|
| `scrollAnchor` | Dernière ancre capturée |
| `lastLayoutWidth` | Largeur collection à la dernière disposition stabilisée |
| `lastLayoutColumns` | Colonnes (ou 1 en liste) à la dernière disposition stabilisée |
| `isRestoringWidthAnchor` | Vrai pendant le seul scroll de restauration largeur |

## Transitions

1. **Capture** : fin de `apply()`, `reflectScrolledClipView`, fin de restauration largeur — si `!isRestoringWidthAnchor` et `isLaidOut`.
2. **Restauration** : `finishWidthRestore()` depuis `layout()` (largeur ou colonnes ≠ derniers stabilisés, ancre présente) et depuis `apply()` si la restauration est encore en attente — un scroll, puis mise à jour `lastLayout*`, puis capture.
3. **`pendingReveal`** : si non nil au début de `layout()`, pas de restauration largeur sur ce passage.

## Calcul `targetOriginY`

Entrées : ancre, attributs de layout après recalcul, `visibleHeight`, `contentHeight`, `rowHeight` (tolérance).

- **primaryCentered** : `itemMidY - visibleHeight/2`, borné à `[0, max(0, contentHeight - visibleHeight)]`.
- **topRow** : `itemFrame.minY + offsetInRow`, même bornage.

Tolérance tests : `abs(actualMidY - visibleMidY) <= rowHeight`.