# Implementation Plan: Clic silencieux

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

## Summary

Interface seulement. `NoteCompactPresentation` passe à 5 statuts et 2 actions ; `AppModel` n'annonce plus le format refusé au clic et ne publie plus de bilan d'écriture réussie (groupe, couple). Modèle, catalogue et chemin d'écriture inchangés.

## Technical Context

Swift 5 / SwiftUI ; cible `MediaHubCulling` seulement. Tests XCTest. Aucune migration.

## Constitution Check

- III (originaux) : aucune écriture ajoutée ou retirée. OK.
- VII (localisation) : une clé nouvelle `NoteCompactPresentation.noteFichierAVerifier`, fr/en. OK.
- VIII (taille) : `NoteCompactPresentation.swift` diminue ; `MediaHubCullingApp.swift` ne grossit pas.

## Fichiers

| Fichier | Changement |
|---|---|
| `Sources/MediaHubCulling/NoteCompactPresentation.swift` | statuts, actions, `groupActions()` |
| `Sources/MediaHubCulling/DecisionPanelState.swift` | `group` sans `canRelease` |
| `Sources/MediaHubCulling/GroupActionPanel.swift` | menu de groupe : `clearNote` |
| `Sources/MediaHubCulling/MediaHubCullingApp.swift` | `performNoteMenuAction`, format au clic, bilans |
| `Sources/MediaHubCulling/Resources/Localizable.xcstrings` | clé nouvelle |
| Tests de présentation, de menu, de groupe, de couple | attentes mises à jour, tests nouveaux |

## Risques

- Une différence réelle n'est plus signalée avant 072. Acceptable : la note affichée reste celle du modèle actuel ; 072 pose la règle.
- Restaurer une écriture n'est plus proposé. La sauvegarde reste faite (073 la rend temporaire).
