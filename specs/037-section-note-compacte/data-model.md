# Data Model: Section Note compacte

**Aucune table ni migration.** Types de présentation uniquement (SwiftUI). Les entités catalogue restent `cull_rating`, file write journal, `rating_sync`.

## Entités existantes (lecture seule pour la UI)

| Entité | Module | Usage compact |
|--------|--------|----------------|
| `DisplayedNote` | CullingCore | Étoiles affichées, review, provenance, differs |
| `FileWriteRecord` | CullingCore | kind, stars, requestedClear, failure |
| `FileWriteKind` | CullingCore | local / pending / verified / failed |
| `RatingSyncState` | CullingCore | relation conflict, etc. |
| `NoteDifferenceContent` | MediaHubCulling | Différence Culling vs fichier |
| `NoteStorageLine` | MediaHubCulling | Aujourd’hui lock vs explanation — remplacé par statut compact |

## Entités de présentation (à créer)

### `NoteCompactStatusID`

Enum miroir des IDs S0–S19 du contrat `statuts.md`.

### `NoteCompactStatusLine`

| Champ | Type | Contrainte |
|-------|------|------------|
| `id` | `NoteCompactStatusID` | Priorité unique via mapper |
| `iconName` | `String` | SF Symbol |
| `shortLabel` | `String` | Une ligne préférée, ≤ ~60 caractères |
| `detailText` | `String` | Texte long pour ⓘ |
| `showsInfoButton` | `Bool` | false si detail vide |

### `NoteMenuActionID`

Enum A1–A9 de `actions.md`.

### `NoteMenuAction`

| Champ | Type | Contrainte |
|-------|------|------------|
| `id` | `NoteMenuActionID` | |
| `title` | `String` | Reprend `FileWriteCopy` / `DecisionRatingCopy` |
| `enabled` | `Bool` | Même booléen que aujourd’hui |
| `danger` | `Bool` | true pour A3 si style destructeur souhaité |

### `NoteCompactPresentation`

| Champ | Type | Contrainte |
|-------|------|------------|
| `starValue` | `Int?` | nil si mixte ou review |
| `starsEnabled` | `Bool` | |
| `mixed` | `Bool` | |
| `status` | `NoteCompactStatusLine?` | nil en groupe sans statut fichier |
| `menuActions` | `[NoteMenuAction]` | Ordre stable : écriture, auth, sync |

**Mapper** : fonction pure `NoteCompactPresentation.make(...)` documentée dans `research.md` section 4.

## Champs `AppModel` réutilisés (pas de nouveau `@Published`)

- `selectedStarValue`, `selectedNoteCaption`, `selectedFileWriteCaption`
- `canWriteSelectedFile`, `canRestoreSelectedFile`, `needsWriteGrant`, `showsNotesActivation`
- `canReleaseSelectedNote`, `ratingConflictText`
- `fileWrites`, `ratingSync`, `fileRatings`
- Méthodes : `rate`, `releaseNote`, `writeSelectedFileRating`, `restoreSelectedFileRating`, `grantWriteAccess`, `activateNotesWriting`

## Citation obligatoire dans tasks

Toute tâche d’implémentation du mapper doit citer : `NoteCompactStatusLine.id`, `NoteCompactPresentation.menuActions`, et `contracts/statuts.md`.