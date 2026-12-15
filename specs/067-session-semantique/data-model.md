# Data model — slice 067

Aucune donnée persistante nouvelle. `SemanticAnalysisPolicy` (préférences) et l'index sémantique ne changent pas.

## SemanticSearchSession (`@MainActor final class`, `ObservableObject`)

| Élément | Type | Rôle |
|---|---|---|
| `status` | `@Published SemanticIndexingStatus` | état publié du run |
| `isResumeDespiteSystemConfirmationPresented` | `@Published Bool` | confirmation « reprendre malgré les conditions » |
| `runToken`, `runScope`, `runLibraryID` | `UUID?`, `WorkScope?`, `Int64?` | identité du run courant |
| `isRunning` | `Bool` (calculé) | `runToken != nil` |
| `progressSnapshot` | `(done, total)?` | dernière progression connue |
| `autoStartTask`, `autoStartScheduleToken`, `countdown` (`SemanticAutoStartCountdown`), `autoStartCountdownTick` | | démarrage automatique et compte à rebours |
| `systemConditionMonitoring` | `SystemConditionMonitoring` | sources thermique et alimentation |
| `systemThrottleReason`, `systemPauseReason` | `SystemThrottleReason?` | ralentissement, pause système |
| `forceResumeDespiteSystem`, `lastWorkerCapDecision`, `cooperativePauseRequestedByUser` | | reprise forcée, dernière décision, pause demandée |
| `systemAutoResumeTask`, `systemMonitorTask` | `Task?` | reprise automatique, surveillance |
| `throughput` (`SemanticThroughputMeter`), `throughputETA` | | débit et estimation |
| `testingClock`, `testingAutoStartDelay`, `testingAutoStartDidFire`, `testingStartCount`, `testingSystemAutoResumeDelay` | | crochets de test |
| `host` | `weak SemanticSessionHost?` | contexte et effets |

### Opérations

| Opération | Effet |
|---|---|
| `start(libraryID:clearingUserPause:)` | gardes, nouveau jeton et portée, état `running(0,0)`, lancement du coordinateur |
| `cancel(keepingModelReadiness:)` | annule le run, état `idle`, débit remis à zéro |
| `displayedLibraryWillChange()` | annule planification et run |
| `libraryWillBeWithdrawn(_:)` | annule le run s'il porte sur cette bibliothèque |
| `publish(_ status:)` | enregistre l'état et l'instantané, puis `host.semanticSessionDidRecord` (façade : `AppModel.applySemanticIndexingStatus`) |
| `loadPolicy()`, `savePolicy(_:)`, `setAutoAnalyzeEnabled(_:)`, `setSkipAnalysisOnBattery(_:)` | politique d'analyse |
| `scheduleAutoStartIfNeeded()`, `cancelAutoStartSchedule()`, `cancelAutoStartFromUser()`, `autoStartCountdownSeconds()` | démarrage automatique |
| `pause()`, `resume()`, `resumeDespiteSystemConditions()`, demande/confirmation/annulation de la confirmation | pause |
| `startSystemConditionMonitoring()`, `tickSystemConditions()`, `handleWorkerCapDecision(_:)` | conditions système |
| `servicesWithPolicy(_:)` | services du coordinateur avec plafond de workers |
| `shutDown()` | annule les six tâches et le run |

## SemanticSessionHost (`@MainActor protocol`, `AnyObject`)

| Membre | Fourni par `AppModel` |
|---|---|
| `semanticHostCatalog`, `semanticHostAccess` | `catalog`, `access` |
| `semanticHostIsUsable` | `fatalError == nil` |
| `selectedLibraryID` | bibliothèque affichée |
| `semanticHostListsLibrary(_:)` | `libraries.contains` |
| `semanticServices` | services configurés |
| `semanticModelReadiness`, `semanticHostModelIsReadyForIndexing` | préparation du modèle |
| `applySemanticModelReadiness(_:)`, `semanticSessionDidRecord(_:)` | effets (préparation ; affichage d'un état enregistré) |
| `publishContentSearchAnalysisStartBlocked(_:)`, `semanticHostClearStartBlocked()`, `refreshContentSearchPanelPresentation()` | affichage |
| `semanticHostFolderSession(_:)`, `semanticHostStoreFolderSession(_:for:)` | sessions de dossier du coordinateur |

## Découpage des fichiers

| Fichier | Contenu |
|---|---|
| `SemanticSearchSession.swift` | état, run et rappels, démarrage automatique, pause, conditions système, arrêt |
| `SemanticSearchSession+Policy.swift` | politique d'analyse (préférences), services avec plafond de workers |
| `SemanticSessionHost.swift` | protocole d'hôte, lecteur de politique batterie hors fil principal |
| `SemanticSessionMeters.swift` | `SemanticThroughputMeter` (débit, estimation), `SemanticAutoStartCountdown` (battement par seconde) |
| `AppModel+SemanticSession.swift` | conformité d'`AppModel` à l'hôte, façade d'une ligne |
| `SemanticSearchSession.hasLiveTasks` | vrai tant qu'une tâche existe ; faux après `shutDown()` |

