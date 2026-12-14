# Vérification slice 055

## TV-007 / TV-001 — échec rouge (avant correctif)

Test : `GridAnchorTests.testPrimaryStaysVisibleAndCenteredAfterWidthShrinksLikeInspector`

Message constaté sur le code sans restauration d’ancre :

```
XCTAssertTrue failed - après rétrécissement type inspecteur : photo 250 (232.5, 16189.0, 194.0, 181.0) hors zone (0.0, 2394.0, 659.0, 720.0)
XCTAssertLessThanOrEqual failed: ("13525.5") is greater than ("195.0") - TV-001 : centre photo 250 écart 13525.5 > une ligne ((0.0, 2394.0, 659.0, 720.0))
```

Cause : au rétrécissement, AppKit reclampait le scroll pendant `layout` et une capture d’ancre `topRow` remplaçait `primaryCentered` avant la restauration.

## Ordre réel sans `apply()` — avant l'épilogue commun

`testPrimaryStaysCenteredWhenWidthShrinksWithoutApply` (sélection par `apply()` à 1 000 pt, puis seulement `frame` étroite, `layoutSubtreeIfNeeded`, `displayIfNeeded`, attente) : **vert** sur le code d'avant. `layout()` appelait déjà `performWidthAnchorRestore()` ; le premier passage recentre. Le défaut est l'absence d'épilogue : `lastLayoutWidth` reste périmé et la capture reste bloquée.

`testManualScrollAfterWidthRestoreIsNotRolledBack` : **rouge** sur le code d'avant.

```
XCTAssertEqualWithAccuracy failed: ("15919.5") is not equal to ("17419.5") +/- ("0.5") - un layout sans changement de largeur ne doit pas ramener l'ancienne ancre
XCTAssertLessThanOrEqual failed: ("1060.5") is greater than ("207.0") - le 2e rétrécissement doit ancrer la position défilée (1060.5 pt), pas l'ancre d'avant le défilement
```

Le layout suivant le défilement manuel de +1 500 pt a rendu exactement ces 1 500 pt (17 419,5 → 15 919,5). Le second rétrécissement est resté sur l'ancienne ancre.

## TV automatisés (après correctif)

```bash
swift test --filter GridAnchorTests
```

10 tests, 0 échec (2026-12-14, après l'épilogue commun). Les six tests historiques restent, plus l'ordre réel sans `apply()` (grille, liste, agrandissement) et l'absence de retour en arrière.

## Défaut persistant dans la vraie app (2026-12-14, retour de Cyril)

Cyril : « la photo cliquée se retrouve en dessous quand on passe de 5 à 3 colonnes ». Les tests ci-dessus montaient `PhotoGridView` seule et passaient. Nouveau fichier `GridAnchorHostedTests` : `PhotoGrid` (NSViewRepresentable) dans un `HStack` SwiftUI avec l'inspecteur de 340 pt conditionnel, clic par `collectionView.onSelectionGesture` (le vrai chemin de `mouseDown`).

Échec avant correctif (4 tests sur 4) : `photo 300 (24.0, 19904.0, 199.0, 185.0) hors zone (0.0, 11556.5, 759.0, 720.0)` (5 → 3 colonnes), idem pour 4 → 3, la photo 640 et le mode liste.

Cause (journal temporaire `NSLog`, retiré) : la **première mise à la taille** de la grille (largeur 0 → 1 100) était traitée comme une transition de largeur. `resizeSubviews` posait `needsWidthAnchorRestore` et `suppressScrollAnchorCapture` ; aucune ancre n'existait encore, donc rien ne les relevait jamais. La capture d'ancre restait gelée pour toute la vie de la vue : `scrollAnchor` restait `nil` et aucune restauration ne se produisait au premier clic. `GridAnchorTests` démarrait avec une frame non nulle et ne voyait pas ce cas.

Correctifs :
- `resizeSubviews` : pas de transition quand la largeur précédente est nulle ou qu'aucune disposition n'a encore été stabilisée ;
- `abandonWidthTransitionIfNothingToRestore()` : une transition sans ancre exploitable relève toujours le gel (appelée depuis `layout()` et `apply()`) ;
- l'ancre est lue **à l'instant du changement de largeur**, sur la disposition d'avant (`currentScrollAnchor()`), et non plus reprise d'une valeur mémorisée possiblement périmée (un clic pose la photo principale par `reflect(reveal: false)` avant que SwiftUI ne rappelle `apply()`) ;
- si une nouvelle photo principale arrive dans le même passage, elle prime sur l'ancre figée ;
- les cellules visibles sont lues dans la disposition (`layoutAttributesForElements`) et non dans `indexPathsForVisibleItems`, qui peut retarder d'un passage.

Après correctif : `GridAnchorHostedTests` 6 tests (clic 5 → 3, 4 → 3, liste, photo lointaine, disparition de l'inspecteur, défilement manuel juste après le clic) et `GridAnchorTests` 10 tests, 0 échec. `./Scripts/test.sh fast` : 1 414 réussis, 52 ignorés, 0 échec.

## Suite rapide

```bash
./Scripts/test.sh fast
```

**2026-12-14** : `PROFILE fast: OK` — 1404 passed, 52 skipped, 0 failed.

**2026-12-14, correctif** : `PROFILE fast: OK` — 1408 passed, 52 skipped, 0 failed.

## Essais manuels (Cyril)

2026-12-14, essais manuels de Cyril via ./Scripts/run-app.sh, distincts des tests automatisés : clic sur une vignette sans sélection dans une grille défilée, passage de 5 à 3 colonnes à l'apparition de l'inspecteur (la photo reste visible et centrée) ; défilement manuel juste après (aucun retour en arrière). Résultat : tout est bon, aucun défaut constaté. Première version du correctif mise en échec par un essai manuel (photo sous la zone visible), puis corrigée : voir « Défaut persistant dans la vraie app ».

## Dette technique connue

L'automate d'état de `PhotoGridView` (sept variables aujourd'hui) pourrait être simplifié ; proposition en quatre variables dans [plan.md](plan.md) (« Automate proposé (non appliqué) »). Non traité dans cette slice.