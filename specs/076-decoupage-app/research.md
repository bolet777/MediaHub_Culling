# Research : Découpage de `MediaHubCullingApp.swift`

## 1. Contenu du fichier (2026-12-15)

| Lignes | Contenu | Destination |
|---|---|---|
| 1–147 | `CullingMain`, `MediaHubCullingApp`, `TitleBarChrome`, `AppWindowRoot`, `TitleBarSpace` (+ vue privée), `AppDelegate` | reste dans `MediaHubCullingApp.swift` |
| 149–231 | `FolderPicker`, `NotesWriteAlert`, `KeywordsWriteAlert`, `DecisionsWriteAlert` | `AppAlerts.swift` |
| 233–284 | `DiscoveryStatus`, `KeywordIndexingStatus`, `KeywordFilter`, `ActivePerson`, `CollectionDraft` | `AppModelStates.swift` |
| 286–302 | `ProgressThrottle` (privé, seul `AppModel` l'utilise) | `AppModel.swift` |
| 304–5527 | `AppModel` | `AppModel.swift` |
| 5528–5533 | `BrowseSnapshot` | `AppModelStates.swift` |

Les seuls types privés au fichier sont `TitleBarSpaceView` (utilisé par `TitleBarSpace`) et `ProgressThrottle` (utilisé par `AppModel`). Chacun reste avec son unique utilisateur. `returnFocusAfterAction` est `fileprivate` dans `AppModel` et reste dans le même fichier.

## 2. Pourquoi la file d'écriture des décisions

C'est la responsabilité la plus détachable qui reste. Elle a la même forme que la file des notes sortie par 062 : époques, travaux, tâche de drainage et écriture d'une photo. Elle touche peu l'état publié : seul `pickNotice` est rafraîchi à la fin, et ce rafraîchissement reste dans `AppModel`.

Ce qu'elle lit d'`AppModel` :

- `catalog`, `access`, `fileObserver` et `fileWriteBackups`, donnés au coordinateur ;
- `refreshPickNotice()`, devenu un rappel.

Points d'appel extérieurs :

| Appel | Endroit dans `AppModel` |
|---|---|
| `enqueuePickWrites` | `schedulePickWrites` |
| abandon des travaux d'une bibliothèque | `abandonUnstartedPickWrites` |
| vidage au changement de bibliothèque | deux endroits |
| arrêt | `shutDown` |

Les autres candidates sont plus liées à l'état publié et à la sélection : décisions et annulation, focus de l'inspecteur, comparaison. Elles relèvent de slices suivantes.

## 3. Couverture existante

- `PickWriteModelTests` : décision de groupe écrite, puis annulation.
- `PickLabelFileTests` : octets, empreinte, sauvegarde.
- Tests catalogue de la synchronisation des décisions.

Il manque une caractérisation des décisions rapides sur une même photo. Elle exerce les époques et le remplacement d'un travail en file. T001 l'ajoute.
