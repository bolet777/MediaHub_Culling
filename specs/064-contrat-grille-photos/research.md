# Research: Réduire le contrat et le couplage de la grille de photos

## 1. Forme du snapshot

**Décision** : `struct PhotoGridSnapshot` avec les mêmes étiquettes que l'ancien `apply`. L'initialiseur résout la sélection (`selection ?? .single(selectedID)`) ; la valeur stockée n'a plus de sélection facultative.

**Pourquoi** : `apply` recevait 13 arguments, dont 8 facultatifs avec valeur par défaut. Une valeur unique rend l'état appliqué lisible et testable. Garder les étiquettes permet aux harnais de passer par une extension de test sans réécrire leurs appels.

**Alternatives écartées** : stocker le snapshot entier dans la grille à la place des champs. `photos` doit changer à un moment précis du `performBatchUpdates`, avant les suppressions et insertions. Les décisions et notes doivent changer avant tout rechargement. Les champs restent donc, posés par étapes nommées.

## 2. Restauration du défilement

**Décision** : `GridScrollKeeper` (classe `@MainActor`) détient l'état de la slice 055 : ancre courante, dernière ancre stable, ancre figée, transition en attente, gel de la capture, restauration en cours, disposition stabilisée. La grille implémente `GridScrollHost` : taille posée ou non, signature de disposition, lecture d'une ancre, restauration vers une ancre.

**Invariant vérifié** : `needsWidthAnchorRestore` n'est vrai que si `suppressScrollAnchorCapture` l'est aussi. Les deux sont posés ensemble (`resizeSubviews`, changement d'effet des noms) et levés ensemble (`finishWidthRestore`, abandon). Les deux entrées de transition se réduisent donc à une seule opération, `beginWidthTransition()`.

**Ordre préservé** : `resizeSubviews` → `layout()` → `apply`. La restauration appelle `reflectScrolledClipView` pendant `isRestoring` ; la capture y reste sans effet.

**Alternatives écartées** : déplacer aussi la révélation de la principale (`pendingReveal`, `lastReflectRevealedPrimary`). Elle dépend de la sélection, pas de l'ancre ; elle reste dans la grille.

## 3. Interactions de la collection

**Décision** : `GridCollectionView` garde la lecture des événements (clavier, souris, menu, glissement) et la garde des raccourcis. Ses 17 fermetures deviennent `weak var owner: GridInteractionOwner?` :

- `perform(_ intent: GridIntent)` pour toute action ;
- quelques lectures : sélection par le modèle, nombre de photos sélectionnées, identité d'une cellule, titre du menu, offre de glissement ;
- comparaison : `handlesCompare` et `cancelCompareMark() -> Bool?`.

**Pourquoi la comparaison reste à part** : si `onCompare` ou `onCancelMark` ne sont pas posés, `C` et Échap ne sont pas pris et passent à la suite (réduction de sélection, AppKit). Une intention seule ferait toujours « prendre » la touche.

**Équivalences vérifiées** : les autres fermetures étaient toujours posées par l'`init` de la grille. La touche était donc prise même sans gestionnaire en aval. `perform` conserve cela.

## 4. Cellules

**Décision** : `GridCellContent` (classe `@MainActor`) possède les quatre sous-vues et l'état commun : photo, demande, chargeur, tâche, rôle, groupe, badge de couple. `PhotoItem` et `PhotoListItem` le composent ; chacun garde sa vue de disposition.

**Différences conservées** :

- vignettes : compteurs de configuration et de mise à jour ; garde d'égalité dans `updateDecision` et `updateNote` ; `updateNote` sans nouvelle annonce ; chrome refait à `isSelected` ; marque « indécodable » si la miniature échoue ;
- liste : compteurs statiques de chargements lancés et annulés ; troncature en fin ; tuile non accessible ; annonce à chaque mise à jour.

**Équivalence** : la liste gardait `shownDecision` et `shownNoteKey` à côté de la pastille et de la bande. `mark.decision` et `band.shown` portent la même valeur : ils sont posés aux mêmes endroits.

## 5. Découpage des fichiers

`PhotoGrid.swift` (2 347 lignes) est découpé avec les extractions :

- `PhotoGridSnapshot.swift` ;
- `GridScrollKeeper.swift` (ancre, restauration pure, gardien) ;
- `GridMetrics.swift` (métriques, déplacement) ;
- `GridCollectionView.swift` (événements, intention) ;
- `PhotoGridCells.swift` (protocole, contenu partagé, deux cellules, deux dispositions) ;
- `PhotoGridCellViews.swift` (tuile, bande, pastille, nom).

- `PhotoGridView.swift` (la vue AppKit et ses deux conformités).

`PhotoGrid.swift` garde le pont, `SelectionRole`, `GridFlowLayout` et `PhotoGridChrome`.
