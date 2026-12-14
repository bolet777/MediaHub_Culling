# Recherche : ancrage du défilement (slice 055)

**Date** : 2026-12-14

## Décision : restauration synchrone dans `PhotoGridView.layout()`

**Choix** : détecter le changement de largeur utile ou de colonnes, recalculer la disposition (`layoutSubtreeIfNeeded` + hauteur du `documentView` comme `pendingReveal`), puis appliquer **un seul** `contentView.bounds.origin.y` borné. Aucun `DispatchQueue.async` pour la restauration.

**Motif** : éviter les courses avec SwiftUI et le scintillement (FR-007). `layout()` est déjà le point où `pendingReveal` s'exécute après recalcul.

**Écarté** : observer KVO sur `bounds` + async — risque de double scroll ; `scrollToVisible` seul — ne centre pas et ne préserve pas l'ancre haut.

## Décision : type pur `GridScrollAnchor` + `GridScrollRestoration`

**Choix** : enum d'ancre (`primaryCentered` / `topRow`) et fonctions pures de capture + calcul d'offset cible, dans `PhotoGrid.swift` (ou extrait interne même fichier), testables sans fenêtre.

**Motif** : TV-001…006 et tolérances « une ligne » se testent avec des rectangles de layout simulés ou une collection réelle.

## Décision : mémorisation de l'ancre

**Choix** : mettre à jour l'ancre à la fin de `apply()`, dans `reflectScrolledClipView` (défilement utilisateur), et après chaque restauration ; **pas** pendant `isRestoringWidthAnchor`.

**Motif** : contrainte Cyril — l'ancre après `scrollIntoView` de `reflect`, pas l'état intermédiaire.

**Priorité** : si `pendingReveal != nil`, le chemin existant dans `layout()` s'exécute d'abord (FR-009).

## Décision : tests TV-007

**Choix** : réduire `PhotoGridView.frame` (ou fenêtre hôte) de ~341 pt, puis `layoutSubtreeIfNeeded` sur la fenêtre — **pas** un appel isolé à `layout()` sans changement de frame.

**Motif** : reproduire le mécanisme AppKit/SwiftUI (géométrie puis disposition).

## Fichiers touchés (confirmés)

| Fichier | Rôle |
|---------|------|
| `Sources/MediaHubCulling/PhotoGrid.swift` | `PhotoGridView`, ancre, restauration |
| `Tests/.../GridAnchorTests.swift` | TV-001…007 (nouveau) |
| `Tests/.../GridScrollTests.swift` | inchangé sauf si helpers partagés |

**Hors scope** : `LibraryWindow.swift`, `GridMetrics`.