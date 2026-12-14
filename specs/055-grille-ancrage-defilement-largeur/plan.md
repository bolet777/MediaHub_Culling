# Plan d'implémentation : ancrage du défilement sur changement de largeur

**Branch** : `055-grille-ancrage-defilement-largeur`  
**Spec** : [spec.md](spec.md)  
**Date** : 2026-12-14

## Résumé

Quand la largeur de la zone collection change (inspecteur, fenêtre, barre latérale), recalculer la disposition puis **un seul** défilement pour conserver la vue : photo principale visible → centrage vertical borné ; sinon → ancrage sur la cellule du haut et son décalage dans la ligne. Mémorisation synchrone, pas de changement `LibraryWindow` / `GridMetrics`.

## Contexte technique

| Élément | Choix |
|---------|--------|
| UI | `PhotoGridView` (AppKit `NSScrollView` + `NSCollectionView`) |
| Calcul pur | `GridScrollAnchor` + `GridScrollRestoration` dans `PhotoGrid.swift` |
| Déclencheur | `layout()` après changement `bounds.width` ou `columns` |
| Async | **Interdit** pour restauration ([research.md](research.md)) |
| Tests | `GridAnchorTests.swift` ; TV-007 par changement de `frame` |

## Constitution

| Principe | Application |
|----------|-------------|
| I | Comportement essayable : clic milieu bibliothèque + inspecteur |
| II | AppKit grille inchangée dans son rôle |
| VI | Tests synthétiques, TV-007 échec documenté avant fix |
| VII | Aucun texte visible nouveau |

## Implémentation `PhotoGridView`

1. **Champs** : `scrollAnchor`, `lastLayoutWidth`, `lastLayoutColumns`, `isRestoringWidthAnchor`.
2. **`captureScrollAnchor()`** : si `!isRestoringWidthAnchor && isLaidOut` ; après `reflect` / scroll utilisateur / restauration.
3. **`apply()`** : appeler `captureScrollAnchor()` en fin (après `reflect` / `revealCurrentPrimary`).
4. **`reflectScrolledClipView`** : `super` puis `captureScrollAnchor()`.
5. **`layout()`** :
   - `super.layout()`
   - `pendingReveal` (inchangé, prioritaire)
   - sinon si largeur/colonnes changent : `prepareContentHeight()` → `targetOriginY` → set `contentView.bounds.origin.y` → capture → maj `lastLayout*`
   - première mise en page : initialiser `lastLayout*` sans restauration.

## Tests (ordre TDD)

1. TV-007 : 600 photos, 1000 pt, photo 250, `frame` −341 pt, layout — **échec** noté dans `verification.md`.
2. TV-001…006 dans `GridAnchorTests.swift`.
3. `./Scripts/test.sh fast`.

## Livrables documentation

- [verification.md](verification.md) (message test rouge + résultats fast)
- Une phrase dans [docs/README.md](../../docs/README.md) si pertinent

## Hors périmètre

`LibraryWindow.swift`, `GridMetrics`, animations, logique sélection/flèches à largeur fixe.

## Correctif avant clôture (2026-12-14)

`layout()` restaurait puis sortait sans stabiliser. `finishWidthRestore()` est l'unique épilogue, appelé par `layout()` et par `apply()` : restaurer, `recordStabilizedLayout()`, vider `widthRestoreAnchor`, `suppressScrollAnchorCapture = false`, `needsWidthAnchorRestore = false`, recapturer l'ancre. `isRestoringWidthAnchor` empêche un second passage pendant le défilement de restauration.

### Automate proposé (non appliqué)

Sept variables aujourd'hui : `scrollAnchor`, `lastStableScrollAnchor`, `widthRestoreAnchor`, `needsWidthAnchorRestore`, `suppressScrollAnchorCapture`, `isRestoringWidthAnchor`, `lastReflectRevealedPrimary`.

Quatre suffisent, sans changer le comportement de la spec :

| Garder | Rôle |
|--------|------|
| `scrollAnchor` | Seule ancre vivante. Une capture vide ne l'efface plus : c'est aujourd'hui le seul rôle de `lastStableScrollAnchor`. |
| `widthRestoreAnchor` | `nil` hors transition. Tant qu'elle est posée, pas de capture (remplace `needsWidthAnchorRestore` et `suppressScrollAnchorCapture`), y compris pendant le `reflect` interne. Vidée dans `finishWidthRestore`, après ce `reflect`. |
| `isRestoringWidthAnchor` | Réentrance seulement. Sans elle, `layout()` rappelé avant `recordStabilizedLayout()` relancerait `finishWidthRestore`. |
| `lastReflectRevealedPrimary` | `reflect` a défilé une nouvelle principale ; `apply` pose `primaryCentered` avant toute capture. Indépendant de la largeur. |

`lastStableScrollAnchor`, `needsWidthAnchorRestore` et `suppressScrollAnchorCapture` sortent. Non appliqué ici : le correctif ne change pas les transitions, seulement leur épilogue commun.