# Implementation Plan: Découpage de `MediaHubCullingApp.swift`

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

## Technical Context

- Swift 6, macOS 14 et suivants.
- Cible touchée : `MediaHubCulling` seulement. Aucun catalogue, aucune migration, aucun texte.
- Tests : `PickWriteModelTests` reçoit une caractérisation. Les suites existantes restent inchangées.

## Constitution Check

- **II. Application native** : SwiftUI et AppKit gardent leur rôle. Les dialogues restent dans l'application.
- **III. Originaux** : l'écriture de `digiKam:PickLabel` est déplacée sans changer de règle. La porte `PickSyncRules.writeGate`, l'empreinte, la sauvegarde et `FileActivitySerializer` restent les mêmes.
- **V. Fil principal** : le coordinateur est `@MainActor`, comme le code d'avant. Les écritures passent toujours par `FileActivitySerializer`.
- **VIII. Taille** : le fichier visé passe sous 200 lignes. `AppModel` perd une responsabilité. La taille restante est justifiée dans `verification.md`.

## Étapes

1. **T001** : caractérisation dans `PickWriteModelTests`. Trois décisions rapides sur une photo, la dernière gagne dans le fichier. Elle doit passer **avant** tout déplacement.
2. **T002** : déplacer sans modification les types qui ne sont pas `AppModel` :
   - `AppAlerts.swift` reçoit les dialogues ;
   - `AppModelStates.swift` reçoit les petits types d'état ;
   - `AppModel.swift` reçoit `AppModel`, `ProgressThrottle` et `BrowseSnapshot`.

   L'application doit compiler.
3. **T003** : `PickWriteCoordinator.swift`.
   - Le code de `drainPickWrites`, `writePick` et `pickFingerprint` y est transféré avec ses gardes et dans le même ordre.
   - Il dépend du catalogue, de l'accès, de l'observateur de fichiers, du dossier de sauvegarde, et d'un rappel `onSettled` (rafraîchir l'avis).
   - Ses méthodes :
     - `enqueue(_:force:rebind:)` ;
     - `abandonUnstarted(where:)`, pour une bibliothèque ;
     - `forgetPending()`, au changement de bibliothèque, comme aujourd'hui : les travaux et les identités sont retirés, les époques et la tâche restent ;
     - `shutDown()`.
4. **T004** : `AppModel` délègue. `schedulePickWrites` garde la préparation et les dialogues, puis appelle `enqueue`.
5. **T005** : tests ciblés, passe complète, mesures, `verification.md`.

## Risques

- **Ordre des effets.** Avant, `pickInFlight` était posé et retiré autour de `writePick`. Le coordinateur garde ce même encadrement.
- **Changement de bibliothèque.** Avant, `pickJobs` et `pickWrittenIdentity` étaient vidés, mais pas `pickEpochs` ni la tâche. `forgetPending()` reproduit exactement cela.
- **Catalogue absent.** Sans catalogue, il n'y a pas de coordinateur, comme pour `noteWrites`. Les gestes de décision ne mettent rien en file.
