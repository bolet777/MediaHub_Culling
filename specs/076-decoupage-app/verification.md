# Vérification : Découpage de `MediaHubCullingApp.swift`

## Mesures

| Fichier | Avant | Après |
|---|---|---|
| `MediaHubCullingApp.swift` | 5 533 | **142** (point d'entrée, scène, fenêtre, délégué) |
| `AppAlerts.swift` | — | 90 (dialogues, inchangés) |
| `AppModelStates.swift` | — | 60 (petits types d'état, inchangés) |
| `AppModel.swift` | — | 5 086 (`AppModel` et son régulateur de progression) |
| `PickWriteCoordinator.swift` | — | 220 |

Contenu d'`AppModel` :

- 5 224 lignes avant, 5 063 après, soit 161 de moins ;
- 101 propriétés publiées, inchangé ;
- membres privés : 9 de moins (5 propriétés et 5 méthodes de file retirées, 1 référence au coordinateur ajoutée).

## Aucun accès élargi (SC-003)

J'ai comparé le corps d'`AppModel` avant et après, ligne à ligne.

- Ce qui est retiré : les propriétés `pickEpochs`, `pickJobs`, `pickInFlight`, `pickWrittenIdentity` et `pickPump`, et les méthodes `enqueuePickWrites`, `startPickPump`, `drainPickWrites`, `pickFingerprint` et `writePick`.
- Ce qui est ajouté :
  - la propriété privée `pickWrites` ;
  - la création du coordinateur avec le catalogue, et sa remise à `nil` en cas d'échec ;
  - quatre délégations : `enqueue`, `abandonUnstarted`, `forgetPending` (deux fois) et `shutDown`.
- Aucun autre changement. Aucun `private` n'est élargi.

## Caractérisation (T001)

`PickWriteModelTests.testRapidDecisionsOnOnePhotoLeaveTheLastOneInTheFile` enchaîne trois décisions rapides sur une photo. Le fichier finit avec la dernière, la file se vide et l'autre photo garde ses octets. Le test est vert sur le code d'avant le déplacement, et vert après.

## Sabotages

Les deux sabotages ont été faits dans des copies jetables des sources, supprimées ensuite.

| Sabotage | Résultat |
|---|---|
| `enqueue` ne lance plus la tâche de drainage. | Attrapé : les deux tests de `PickWriteModelTests` échouent. |
| L'identité produite par une écriture n'est plus mémorisée (`writtenIdentity`). | **Pas attrapé.** L'annulation passe quand même, parce que l'écriture enregistre aussi la nouvelle taille et la nouvelle date au catalogue, et que le fichier y correspond. Ce trou de couverture existait déjà avant 076 ; le code n'a pas changé. Le cas qui le révélerait : une annulation pendant que l'enregistrement au catalogue échoue. Je le signale sans le corriger, car c'est hors périmètre. |

## Passe complète (SC-004)

`./Scripts/test.sh full`, 2026-12-15 : **2 413 réussis, 82 sautés, 0 échec**. C'est un test de plus qu'en 075 : la caractérisation.

## Écarts et justification de taille

- **Fin d'écriture.** `writePick` faisait `await MainActor.run { refreshPickNotice() }`. Le coordinateur appelle directement `onSettled()`. Il est lui-même `@MainActor`, donc l'acteur est le même ; seul le saut explicite est supprimé.
- **Imports.** `MediaHubCullingApp.swift` perd `Combine` et `CullingMedia`, devenus inutiles.
- **`AppModel.swift` reste à 5 086 lignes.** C'est le même hotspot que l'audit F1 ; le fichier ne grossit pas, il perd la file d'écriture des décisions. Les responsabilités suivantes sont les plus grosses. Chacune demande une vraie extraction, pas un simple déplacement en extensions, qui obligerait à élargir les `private` :

  | Responsabilité | Taille |
  |---|---|
  | Décisions, annulation de groupe et écritures de note | ~750 lignes |
  | Focus de l'inspecteur et écritures en attente | ~550 lignes |
  | Glisser vers une collection et synchronisation de lecture des décisions | ~300 lignes |
  | Comparaison | ~320 lignes |
  | Sélection et changement de bibliothèque | ~130 lignes |
