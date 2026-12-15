# Research: Stabiliser le contrat de la zone décision/note

## 1. Contrat actuel (2026-12-15, après 063)

`DecisionCommandBar` a 31 propriétés d'entrée, dont 6 fermetures. Deux appelants :

- `DecisionPanel` (photo seule) : calcule dans la vue la différence de note, l'enregistrement d'écriture, la note externe, la ligne de stockage et trois booléens de boutons ;
- `GroupActionPanel` (groupe, couple) : calcule dans la vue l'état de décision, le résumé des notes, la légende de groupe, la mise en évidence de « Sans note » et le menu.

## 2. Constat : un chemin d'affichage inaccessible

Les deux appelants passent `compactRating: true`. Dans la barre :

- la ligne de stockage s'affiche seulement si `showsFileWrite && !compactRating` ;
- `FileWriteRow` (Écrire, Restaurer, Autoriser) seulement si `showsFileWrite, !compactRating` ;
- `groupedBody` seulement si `!compact`.

Ces trois éléments ne sont jamais affichés. `InspectorNoteGroupTests` vérifie déjà l'absence de `decision-rating-provenance`, marqueur de `groupedBody`. Les paramètres `showsFileWrite`, `fileRestore`, `fileGrantTitle`, `fileGrant`, `compactRating`, `storage`, `showWriteButton`, `showRestoreButton`, `showGrantButton` n'ont donc aucun effet visible.

Constat complémentaire pendant l'implémentation : le chemin compact, seul affiché, n'appelle pas non plus la carte « Notes différentes » (`differenceCard`, `resolveMenu`, `markView`, `sideLabel`), ni le bouton « Sans note » (`clearButton`), ni le bouton de libération (`releaseButton`). Les paramètres `clearHighlighted`, `releaseEnabled`, `release`, `noteDifference`, `resolveWriteEnabled` et `fileWrite` (résolution) n'ont donc aucun effet visible. La différence, la libération et l'écriture passent par la ligne d'état compacte et le menu d'options, déjà construits par `noteCompactPresentation`.

**Décision** : les retirer avec le code qu'ils servaient. Aucun changement visible. Deux clés de traduction n'étaient lues que par ce code (`DecisionRatingCopy.clearHelp`, `DecisionRatingCopy.resolveMenuLabel`) ; le test du catalogue les signale orphelines, elles sont retirées. Les fonctions pures de `NotePanelPresentation` restent : `difference`, `readAgrees` et `showsManualWrite` servent encore à `noteCompactInput` (la différence y devient la ligne d'état compacte) ; `storage` n'a plus d'appelant en production mais reste testée, sa suppression est laissée à une décision séparée.

`clearSelected` vaut `false` dans les deux appelants ; il reste dans l'état (valeur par défaut `false`) car il porte une règle visuelle réelle de `DecisionClearCommand`.

`GroupActionPanel.activeDecision` et `GroupActionPanel.clearSelected` ne sont lus nulle part : retirés.

## 3. Décision : builders statiques sur l'état, entrées par valeurs

- `DecisionPanelState.single(...)` : reçoit décision, présence de sélection, note, légende, présentation compacte. Calcule activation, gomme et valeur accessible.
- `DecisionPanelState.group(...)` : reçoit identités, décisions, clés de note, identité de couple seul, libération possible, bilan de couple. Compose `CompactDecisionState`, `GroupRatingSummary`, la légende de groupe et `NoteCompactPresentation.groupStatus/groupActions`.

**Rejeté** : une extension d'`AppModel` qui rendrait l'état — ajouterait une responsabilité à `AppModel` (principe VIII). **Rejeté** : un protocole de source d'état — abstraction spéculative.

## 4. Actions

`DecisionPanelActions` groupe `perform`, `rate`, `noteMenu` : les seuls gestes atteignables. Les deux appelants gardent leurs fermetures actuelles (passage par `performFromInspector`, menu de groupe limité à deux actions).

## 5. Couverture existante

- Matrice couple : `InspectorDecisionTests.testCoupleWithOnlyTheJpegDecidedKeepsItsButtonActive`, `testCoupleFollowsTheGroupRulesForBothFiles` ; bilan : `InspectorNoteGroupTests.testCoupleReportStaysTiedToTheNoteAndToEachFile`.
- Repère actif : `InspectorDecisionTests.testChoicesShareOneRowAndOneGeometryInEveryState`, `DecisionPresentationTests`.
- Différence, fraîcheur : `DecisionPresentationTests`, `FileWriteFreshnessTests`.

Ajout : `DecisionPanelStateTests`, matrice au niveau des builders.
