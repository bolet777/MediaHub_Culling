# Vérification : 066 Stabiliser le contrat de la zone décision/note

**Date** : 2026-12-15

**Statut** : close le 2026-12-15 ; tests automatisés et passe complète verts ; contrôle manuel réussi ; commit local dédié.

## 1. Périmètre réalisé

- `DecisionPanelState` (immuable, `Equatable`) et `DecisionPanelActions` dans `Sources/MediaHubCulling/DecisionPanelState.swift` (97 lignes), avec deux builders purs : `single` (une photo) et `group` (groupe, couple). Ils composent les règles existantes (`CompactDecisionState`, `GroupRatingSummary`, `NoteCompactPresentation`), sans lire fichier, catalogue, `AppModel` ni vue.
- `DecisionCommandBar` reçoit `state` et `actions` : **2 propriétés d'entrée au lieu de 31** (SC-002).
- `DecisionPanel` et `GroupActionPanel` lisent les faits dans `AppModel` et appellent un builder ; ils ne calculent plus la présentation. Propriétés mortes `GroupActionPanel.activeDecision` et `.clearSelected` retirées.
- Code d'affichage inaccessible retiré (`research.md` §2) : chemin non compact (`groupedBody`, `storageLine`, `FileWriteRow`), carte « Notes différentes » jamais appelée (`differenceCard`, `resolveMenu`, `markView`, `sideLabel`), boutons `clearButton` et `releaseButton`. Deux clés de traduction devenues orphelines retirées du catalogue (`DecisionRatingCopy.clearHelp`, `DecisionRatingCopy.resolveMenuLabel`).
- Tailles : `DecisionCommandBar.swift` 1 381 → 1 085 lignes ; `DecisionPanel.swift` −71 ; `GroupActionPanel.swift` −82 net. Aucun accès élargi, aucune API publique, aucun texte nouveau.

## 2. Ligne de base (T001)

```sh
swift test --filter 'DecisionPresentationTests|DecisionCommandBronzeTests|DecisionAccessibilityTests|InspectorDecisionTests|InspectorRatingClickTests|InspectorNoteGroupTests|InspectorNoteMenuTests|InspectorNoteStatusTests|InspectorFocusTests|InspectorNoWriteTests|FileWriteFreshnessTests|InspectorTargetSizeTests|InspectorAccessibilityTests|InspectorSnapshotTests|InspectorHeightBudgetTests|InspectorLayoutTests|InspectorStatesTests'
```

Avant modification : **54 tests, 1 sauté, 0 échec**.

## 3. Builders (T002-T004)

`DecisionPanelStateTests` : 9 tests, 0 échec. Sans sélection ; photo décidée ; photo sans décision ; ligne de note et présentation compacte ; groupe uniforme ; groupe mixte (phrase, statut, menu) ; groupe sans note ni décision ; tout « à vérifier » ; couple seul avec décisions différentes et bilan, comparé à la règle de groupe.

## 4. Après extraction (T008-T010)

Même filtre + `DecisionPanelStateTests|LocalizationLiteralCeilingTests|LocalizationCatalogTests|PhaseTwoLocalizationTests` : **81 tests, 1 sauté, 0 échec**.

Premier passage : 2 échecs de localisation attendus — clés orphelines après retrait du code mort, plafond absent pour le nouveau fichier. Corrigés (clés retirées, plafond 0), sans toucher aux assertions.

Les suites hébergées passent sans modification : géométrie du repère actif, couple, groupe, focus, cibles, VoiceOver, budget de hauteur.

## 5. Clôture automatique (T011)

```sh
swift build
./Scripts/test.sh full
```

Le 2026-12-15, journal `.build/test-profile-048-full-20261215-083154.log` : **2 337 réussis, 81 sautés, 0 échec** (CullingCore 492, CullingMedia 778 dont 62 sautés, MediaHubCulling 1 148 dont 19 sautés). Durée murale : 393 s. Première passe, sans échec.

## 6. Contrôle manuel (T012)

Réussi, rapporté par l'auteur le 2026-12-15 : parcours de [quickstart.md](quickstart.md). Distinct des tests automatisés.

## 7. Limites

- `NotePanelPresentation.storage` n'a plus d'appelant en production ; gardé avec ses tests, à décider séparément.
- `AppModel.selectedClearHighlighted` n'a plus aucun lecteur. D'autres propriétés ne sont plus lues par ces vues mais restent utilisées ailleurs ou par les tests (`canReleaseSelectedNote`, `needsWriteGrant`, `canRestoreSelectedFile`, `showsNotesActivation`, `selectedWriteWouldReplaceFile`). Leur revue est hors périmètre.
- Rendu réel et VoiceOver non écoutés par les tests hors écran.
