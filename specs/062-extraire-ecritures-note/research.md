# Research: Extraire la coordination des écritures de note

## 1. Ce qui est réutilisé du patron `RelocationModel`

**Decision**: réutiliser quatre éléments, et seulement ceux-là.

1. Un type `@MainActor` distinct possède réellement l’état mutable et la tâche. Une extension d’`AppModel` ne suffit pas.
2. `AppModel` crée ce type une fois, après l’ouverture du catalogue, et lui injecte ses dépendances. Les retours vers l’application sont des fermetures qui capturent `AppModel` faiblement.
3. La tâche a un propriétaire et `shutDown()` l’annule. Un résultat arrivé pour une époque dépassée ne modifie pas l’état nouveau.
4. Les types restent concrets, internes au module, sans API publique et sans protocole générique.

**Rationale**: la slice 061 a déjà montré que ce quartet retire une responsabilité d’`AppModel` sans élargir ses accès privés et sans créer de second catalogue. La file de notes a le même problème de propriété : elle vit aujourd’hui dans `AppModel` (`directQueue`, `fileWriteEpochs`, `directValueInFlight`, `directWritePump`, `drainDirectFileWrites`).

**Alternatives considered**:

- Copier `RelocationModel` tel quel, y compris `ObservableObject` et l’observation par les vues : rejeté, section 2.
- Reprendre `activate` / `deactivate` au changement de bibliothèque : rejeté, section 6.
- Introduire un protocole d’écriture commun aux notes, décisions et mots-clés : rejeté, aucun second usage n’est dans cette slice.

## 2. Ce qui n’est pas réutilisé

**Decision**: `NoteWriteCoordinator` n’est pas un `ObservableObject`. Aucune vue ne le reçoit. L’état visible, les autorisations et les interactions restent sur `AppModel`.

**Rationale**: `RelocationModel` est observable parce que `RelocationSheet` et `RelocationProposalViews` doivent cesser d’observer `AppModel` pour leur session. Ici, la demande inverse est explicite : la façade minimale garde les accords, les messages, les indicateurs et les gestes. Publier la file créerait une seconde source d’observation et une publication que la constitution n’autorise pas sans besoin. Les vues lisent déjà `noteCompactInput`, `fileWriteInFlight` et les légendes via `AppModel`.

**Alternatives considered**:

- `@Published` sur le coordinateur, observé par l’inspecteur : rejeté, déplace l’état visible hors de la façade.
- `EnvironmentObject` : rejeté, masque la dépendance et élargit sa portée.
- Laisser les vues interroger le coordinateur « au cas où » : rejeté, la spec exige zéro dépendance des vues.

## 3. Frontière de propriété

**Decision**: le coordinateur possède `DirectFileWriteQueue`, `FileWriteEpochs` des notes, `directValueInFlight`, la tâche de drainage, l’abandon des écritures pas commencées et le rebase d’une intention encore en attente. `AppModel` possède les notes locales, les notes lues, les enregistrements d’écriture, les diagnostics affichés, le signet, les trois accords, les dialogues, le focus, le grand livre de groupe et le bilan de couple.

**Rationale**: la file et la boucle sont le hotspot désigné par l’audit. Les trois faits de note et les accords sont déjà des responsabilités distinctes, observées et traduites par l’application. Les époques de décision (`pickEpochs`) et la file de mots-clés restent dans `AppModel`.

**Alternatives considered**:

- Déplacer aussi `prepareWriteAccess` et les dialogues : rejeté, ce sont les interactions que la façade doit garder.
- Déplacer le grand livre de groupe dans le coordinateur : rejeté, le bilan par membre est un texte d’application, pas un état de file.
- Rendre la file privée au point de casser le test unitaire existant de `DirectFileWriteQueue` : rejeté, ce test observe le type de file, pas `AppModel`. Le type reste où il est.

## 4. Intention immuable et droit relu

**Decision**: `AppModel` fige, au dépôt, l’identité de photo et de fichier, la valeur, le droit alors considéré et l’époque courante. Avant le remplacement, l’exécution relit l’époque et l’accord des notes dans le catalogue. Un accord retiré ou une époque avancée produit un abandon sans écrire. Le droit figé ne sert pas de permission durable.

**Rationale**: c’est déjà le comportement. `scheduleDirectFileWrite` ne dépose qu’après `prepareWriteAccess`. `performDirectWrite` et `DirectFileWriteExecution.write` relisent `notesWriteEnabled` et l’époque après l’attente, donc une désactivation retenue par `DirectFileWriteProbe` empêche encore le remplacement. Une nouvelle étoile seule ne fait pas avancer l’époque : le remplacement engagé finit, puis la dernière intention suit.

**Alternatives considered**:

- Ne capturer le droit que dans l’intention, sans relecture : rejeté, une désactivation avant remplacement écrirait encore.
- Faire avancer l’époque à chaque nouvelle étoile : rejeté, cela abandonnerait le remplacement déjà engagé et changerait l’ordre actuel.
- Relire le droit dans `AppModel.libraries` depuis le coordinateur : rejeté, cela lirait l’état privé de l’application. La relecture passe par le `Catalog` injecté, comme l’exécution le fait déjà.

## 5. Résultats et rebase

**Decision**: le coordinateur exécute hors du thread d’interface, via `FileActivitySerializer` et `DirectFileWriteExecution`, puis remet un `DirectFileOutcome`. Il applique lui-même le rebase à sa file lorsque le résultat contient l’identité produite et que le fichier correspond encore. `AppModel` applique le diagnostic visible, l’enregistrement d’échec et le bilan de groupe ou de couple. Le cas `skipped` ne pose ni échec ni message.

**Rationale**: `applyDirectOutcome` mélange aujourd’hui un effet de file (`rebasePendingWrite`) et des effets d’application (`decisionError`, `recordFileWrite`, grand livre). Seul le rebase est de la file. L’enregistrement de succès reste produit par `FileWriteCoordination.ecrireUnePhoto`, appelé depuis l’exécution actuelle : ce chemin ne change pas. `fileStill` utilise l’observateur injecté et reste du côté du coordinateur, puisqu’il décide si l’intention en attente reprend l’identité produite.

**Alternatives considered**:

- Laisser `AppModel` appeler `rebasePendingWrite` : rejeté, il redeviendrait propriétaire de l’état interne de la file.
- Faire enregistrer le succès par la façade : rejeté, cela déplacerait une écriture catalogue déjà située dans la coordination média.
- Un type de résultat nouveau : rejeté, `DirectFileOutcome` distingue déjà l’abandon, le refus et le résultat avec diagnostic et identité de rebase.

## 6. Changement de bibliothèque

**Decision**: sélectionner une autre bibliothèque ne vide pas la file de notes, n’annule pas sa tâche et n’avance pas les époques de note. L’intention reste celle de la photo d’origine. L’état affiché de la nouvelle bibliothèque vient de ses propres observations. Le coordinateur n’a pas d’équivalent de `RelocationModel.deactivate()` branché sur `select(libraryID:)`.

**Rationale**: `select(libraryID:)` vide aujourd’hui les dictionnaires affichés, annule la portée et retire les travaux de décision en attente. Il ne touche ni `directQueue`, ni `directWritePump`, ni `fileWriteEpochs`. Reprendre le cycle de vie du rapprochement transformerait un changement de bibliothèque en désactivation des notes. La caractérisation manquante doit verrouiller ce fait, pas le « corriger ».

**Alternatives considered**:

- Annuler la file au changement de bibliothèque, par symétrie avec le rapprochement ou avec `pickJobs` : rejeté, changement de comportement.
- Conserver une file par bibliothèque : rejeté, la file actuelle est unique et les identités de photo suffisent.
- Appliquer le diagnostic tardif comme légende de la photo sélectionnée dans la nouvelle bibliothèque : rejeté, le résultat reste attaché à la photo d’origine. Le message global déjà produit par `decisionError` reste celui de la façade actuelle.

## 7. Dépendances injectées

**Decision**: l’initialiseur reçoit `Catalog`, `LibraryAccess`, `FileObserving`, le dossier de sauvegarde, une fermeture de résultat et une fermeture de vie de la tâche (`démarrée` avec le compteur de lancements, `inactive`). Les deux fermetures capturent `AppModel` faiblement. `FileActivitySerializer.shared`, `DirectFileWriteExecution` et `DirectFileWriteProbe` restent les points d’appel actuels, pas des protocoles injectés.

**Rationale**: ce sont les dépendances que `drainDirectFileWrites` et `performDirectWrite` utilisent déjà. Les fermetures évitent un cycle de rétention et évitent de passer `AppModel`. Injecter un exécuteur remplaçable serait une abstraction sans second appelant : la sonde existante suffit aux tests qui retiennent le remplacement.

**Alternatives considered**:

- Passer `AppModel` au coordinateur : rejeté, ouvre tout l’état privé.
- Protocole `NoteWriting` pour les tests : rejeté, spéculatif. Le test de file reste sur `DirectFileWriteQueue` ; les tests de comportement restent sur `AppModel` et la sonde.
- Nouveau sérialiseur : rejeté, `FileActivitySerializer` est déjà la barrière partagée avec les autres travaux fichier.

## 8. Essais déjà suffisants et essai manquant

**Decision**: ne pas ajouter de test pour un risque déjà affirmé.

| Risque demandé | Couverture actuelle | Ajout |
|---|---|---|
| Intentions rapides | `testStarChangesWriteTheLastIntentionAndLeaveTheOtherPhotoUntouched`, `testASuspendedWriteRunsOffTheMainThreadAndKeepsTheLastIntention`, `testTheQueueKeepsTheLastPendingIntentionForEachPhoto` | aucun |
| Désactivation avant remplacement | `testDisablingNotesStopsTheWriteHeldBeforeReplace` | aucun |
| Résultat périmé | la même désactivation, plus `testAGroupAndAReleaseDropWritesThatHaveNotReplacedTheFile` : l’époque avance et le remplacement retenu n’écrit pas | aucun |
| Refus | accès, format, fichier externe et structure dans `FileWriteModelTests` et les suites de protection | aucun |
| Restauration | suites modèle et `FileWriteProtectionTests` / `HEICFileWriteProtectionTests` | aucun |
| Portée active, écriture en attente, changement de bibliothèque | absente : aucun test de note ne sélectionne une seconde bibliothèque pendant une écriture retenue | une caractérisation |

**Rationale**: le principe VI interdit d’ajouter un test sans risque nouveau. L’audit et la lecture de `select(libraryID:)` isolent un seul trou. La caractérisation utilise deux catalogues temporaires, une portée active sur la première bibliothèque, `DirectFileWriteProbe` pour retenir le remplacement, puis `select` de la seconde bibliothèque.

**Alternatives considered**:

- Réécrire les tests de file pour viser des méthodes privées du coordinateur : rejeté, ils doivent continuer d’observer les octets, les enregistrements et l’état visible.
- Plusieurs courses concurrentes en plus de la caractérisation : rejeté, une course déterministe couvre le risque identifié.

## 9. Aucun point à clarifier

Le propriétaire, la façade, le sort du changement de bibliothèque, les exclusions et les tests sont fixés par la demande, l’audit, la constitution et le code actuel. Aucun choix produit bloquant ne reste ouvert.
