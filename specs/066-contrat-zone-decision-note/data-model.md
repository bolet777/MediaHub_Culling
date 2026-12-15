# Data Model: Stabiliser le contrat de la zone décision/note

Valeurs en mémoire uniquement.

## DecisionPanelState (immuable, Equatable)

| Champ | Sens | Photo seule | Groupe / couple |
|---|---|---|---|
| `active` | décision mise en évidence | décision sélectionnée | `CompactDecisionState.active` |
| `clearSelected` | gomme mise en évidence | `false` | `false` |
| `commandsEnabled` | boutons de décision actifs | sélection présente | `true` |
| `clearEnabled` | gomme active | sélection et décision posée | `CompactDecisionState.clearEnabled` |
| `decisionAccessibleValue` | valeur VoiceOver | `DecisionPanel.stateText` | `CompactDecisionState.accessibleValue` |
| `variedSummary` | « Décisions variées » | `nil` | `CompactDecisionState.variedSummary` |
| `rating` | note affichée | note sélectionnée | note uniforme |
| `ratingMixed` | notes mixtes | `false` | non uniforme et cible non vide |
| `ratingCaption` | légende | légende sélectionnée | légende de groupe |
| `ratingEnabled` | étoiles actives | sélection présente | `true` |
| `noteStatus` | ligne d'état compacte | présentation compacte | `groupStatus(légende)` |
| `noteMenuActions` | menu d'options | présentation compacte | `groupActions(canRelease:)` |
| `writeReport` | bilan par fichier du couple | `nil` | bilan de l'application |

## DecisionPanelActions

| Champ | Type |
|---|---|
| `perform` | `(DecisionAction) -> Void` |
| `rate` | `(PhotoRating?) -> Void` |
| `noteMenu` | `(NoteMenuActionID) -> Void` |
