# Data Model : Inspecteur droit simplifié

**Aucune donnée persistante n’est ajoutée.** Pas de migration, pas de table, pas de colonne, pas de nouvelle clé de préférence, pas de fichier à côté des photos. Les entités ci-dessous sont des **valeurs de présentation** dérivées d’états déjà existants, recalculées à chaque rendu. Elles se testent sans fenêtre.

## Entités existantes réutilisées (non modifiées)

| Entité | Source | Usage |
|---|---|---|
| `Photo`, `BrowseEntry`, `CapturePair` | `CullingCore` | identité de l’entrée, membres, relation de couple |
| `AppModel.consultedByEntry` | `MediaHubCullingApp.swift` | fichier consulté d’un couple |
| `PhotoDecision`, `DecisionAction` | `CullingCore` | décision affichée |
| `DisplayedNote`, `FileWriteRecord`, `RatingSyncState` | `CullingCore` | note et écriture |
| `DecisionChoiceStyle`, `DecisionMarkStyle` | `MediaHubCulling` | état actif des boutons |
| `EtatDepliage` | `InspectorFold.swift` | dépliage des sections |
| `advanceAfterDecision`, `automaticTechnicalReading` | UserDefaults | préférences, clés inchangées |

## Valeurs de présentation nouvelles

### `InspectorContext`

Dérivé de la sélection : `single`, `couple`, `separatedMember`, `group`. Règle : `group` si `actionTargetPhotoIDs().count >= 2` (règle actuelle de `PhotoPreview`) ; sinon `couple` si `pairContext(for:)` est non nul et groupé ; `separatedMember` si non groupé et lié ; sinon `single`. Un couple groupé a donc deux fichiers cibles et suit les règles de groupe pour la décision et la note, avec l’en-tête de couple.

### `InspectorHeaderModel`

`title`, `badge` (« DNG + JPG » ou aucun), `filesLabel` (« 2 fichiers », « 2 fichiers · séparés » ou aucun), `subtitle` (groupe seulement), `availabilityMessage` (membre manquant ou indisponible), `menuActions` (liste vide = menu absent), `fileDetails` (par membre : nom, format, taille, disponibilité).

### `PreviewInfoLine`

`memberPrefix` (couple), `format`, `size`, `modifiedAbbrev` ; dérivé du fichier consulté. Formatage : `Format.bytes`, date abrégée fr_FR.

### `MemberPickerState`

`visible` (couple groupé), `consulted` (`jpeg` ou `dng`), `jpegAvailable`, `dngAvailable`, `accessibleValue`. Dérivé de `consultedByEntry` et des membres.

### `CompactDecisionState`

`active` (`keep`, `maybe`, `reject` ou aucun), `clearEnabled`, `variedSummary` (chaîne ou aucune), `accessibleValue`. Règle : `active` n’existe que si toutes les décisions de la cible sont identiques ; `variedSummary` n’existe que si elles diffèrent.

### `NoteCompactInput` (modifié) et `NoteCompactStatusID`

- `NoteCompactInput` reçoit **`writtenFileFreshness: WrittenFileFreshness`** (`fresh`, `changed`, `unconfirmed`), **avec la valeur par défaut `.fresh`** pour que les initialisations existantes et `NoteCompactStatusTests` restent valides. Calcul : `FileWriteCopy.freshness(record:photoSize:photoMTime:)`, version interne qui reprend `stale` sans le dupliquer (`stale` appelle `freshness`). Partition identique à `verifiedLine` : non périmé → `fresh` ; périmé avec `adoptedSize == nil` → `unconfirmed` ; périmé avec `adoptedSize` connu → `changed`.
- `NoteCompactStatusID` reçoit **`writtenFileChanged`** et **`writtenFileUnconfirmed`** (S7a, S7b).
- `NoteCompactStatusLine` reçoit **`needsAttention: Bool`**, dérivé de l’id (liste dans [contracts/note.md](contracts/note.md)).
- `resolveStatus` : dans la branche `.verified` avec `readAgrees`, sans conflit ni différence, retourne `writtenVerified` si `fresh`, sinon l’un des deux nouveaux statuts. Aucun autre chemin ne change.

### `InspectorFooterModel`

`advanceOn`, `advanceEnabled`, `advanceNote` (phrase d’inhibition ou aucune), `advanceHelp`, `settingsOpen`. `settingsOpen` est un état de vue, jamais persisté.

### `EtatDepliage` (étendu)

Ajoute `fileDetailsOpen: Bool` (défaut `false`). Les autres champs et leurs défauts sont inchangés. Mémoire de la fenêtre ; aucune persistance.

## Règles et invariants

1. Les valeurs de présentation ne contiennent aucun accès au catalogue ni au disque. Les seules lectures sont celles des états que `AppModel` publie déjà.
2. Aucune valeur ne désigne une cible d’action : `actionTargetPhotoIDs()` reste la seule source.
3. `MemberPickerState.consulted` n’est jamais lu pour décider d’une écriture.
4. Un statut d’écriture n’est calculé que pour la photo seule (`single`, `separatedMember`) ; jamais pour un groupe ni un couple.
5. `writtenFileFreshness` n’est qu’une comparaison de taille et de date déjà enregistrées avec celles de la photo publiée.

## Compatibilité

- Catalogue : version de schéma inchangée.
- Préférences : `advanceAfterDecision`, `automaticTechnicalReading` conservent clé et valeur.
- Tests existants : `NoteCompactStatusTests` doit continuer de passer sans changement pour tout cas `fresh` ; les cas `changed` et `unconfirmed` sont de nouveaux cas, pas des modifications d’assertions.
