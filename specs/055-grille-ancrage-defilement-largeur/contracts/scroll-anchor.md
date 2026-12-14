# Contrat : restauration du défilement sur changement de largeur

## Déclencheurs de restauration

La restauration s'exécute dans `PhotoGridView.layout()`, et dans `apply()` si elle est encore en attente, quand :

1. `pendingReveal == nil` (sinon chemin 009 prioritaire).
2. `isLaidOut == true`.
3. `collectionView.bounds.width != lastLayoutWidth` **ou** `columns != lastLayoutColumns`.

## Séquence (une fois par changement détecté)

`finishWidthRestore()`, depuis `layout()` et depuis `apply()` si la restauration est encore en attente :

1. `collectionView.layoutSubtreeIfNeeded()`
2. Ajuster la hauteur du `documentView` si contenu plus haut que le cadre (même logique que `pendingReveal`).
3. `targetY = GridScrollRestoration.targetOriginY(...)`
4. `contentView.bounds.origin.y = targetY` (borné).
5. `recordStabilizedLayout()`, vider l'ancre figée au début du changement, rouvrir la capture, `needsWidthAnchorRestore = false`, puis `captureScrollAnchor()`.

Pas d'`async`. `layout()` ne s'arrête plus après l'étape 4.

## Capture d'ancre

Après chaque `apply()` complet, chaque `reflectScrolledClipView`, et l'étape 5 ci-dessus.

Si photo principale entièrement visible → `primaryCentered`. Sinon → `topRow` avec la cellule au `minY` minimal parmi les index visibles.

## Tests (TV)

Voir [spec.md](../spec.md) § Vérification automatisée. TV-007 : changement de **frame** puis layout subtree, échec documenté dans `verification.md` avant correctif.