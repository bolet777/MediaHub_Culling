# Feature Specification: Découpage de `MediaHubCullingApp.swift`

**Feature Branch**: `076-decoupage-app` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: décision de l'auteur du 2026-12-15 : « allons-y pour le découpage de MediaHubCullingApp.swift ». Le fichier fait 5 533 lignes, alors que la constitution (principe VIII) demande de rester sous 500 lignes et de justifier tout fichier de plus de 800 lignes.

**Mesure avant** (2026-12-15) :

- `MediaHubCullingApp.swift` : 5 533 lignes.
- Lignes 1 à 303 : 16 types qui ne sont pas `AppModel` (point d'entrée, fenêtre, délégué, dialogues, états).
- `AppModel` occupe les lignes 304 à 5 527, soit 5 224 lignes. Il a 101 propriétés publiées et 261 membres privés.
- Les slices 061 à 069 ont déjà sorti d'`AppModel` le rapprochement, les écritures de note, la projection, les filtres et la session sémantique.

**Règles de l'audit** (`docs/06-audit-complexite-et-slices.md`, F1) :

- ne pas élargir les propriétés `private` en bloc ;
- un simple déplacement en extensions ne réduit pas le couplage.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Rien ne change pour la personne (Priority: P1)

Aucun comportement, texte ou écran ne change. Cela vaut pour les décisions, leur écriture dans les fichiers (`digiKam:PickLabel`), l'annulation, le changement de bibliothèque et la fermeture.

**Independent Test**: passe complète ; `PickWriteModelTests`.

**Acceptance Scenarios**:

1. **Given** l'écriture des décisions activée, **When** on décide puis on annule, **Then** le fichier reçoit la décision puis la retrouve comme avant.
2. **Given** plusieurs décisions rapides sur une même photo, **When** la file se vide, **Then** le fichier porte la dernière décision.

### User Story 2 - Le code se lit par responsabilité (Priority: P1)

Chaque fichier porte un rôle :

- le point d'entrée et la fenêtre ;
- les dialogues ;
- les petits types d'état ;
- le modèle ;
- la file d'écriture des décisions.

La file d'écriture des décisions (époques, travaux, tâche, identité écrite) quitte `AppModel` pour un coordinateur non observé, sur le patron de `NoteWriteCoordinator` (062).

**Independent Test**: lecture du code ; nombre de lignes.

## Requirements *(mandatory)*

- **FR-001** : `MediaHubCullingApp.swift` ne garde que le point d'entrée, la scène, la fenêtre et le délégué d'application.
- **FR-002** : les dialogues (`FolderPicker`, `NotesWriteAlert`, `KeywordsWriteAlert`, `DecisionsWriteAlert`) passent dans leur propre fichier, sans changement.
- **FR-003** : les petits types d'état (`DiscoveryStatus`, `KeywordIndexingStatus`, `KeywordFilter`, `ActivePerson`, `CollectionDraft`, `BrowseSnapshot`) passent dans leur propre fichier, sans changement.
- **FR-004** : `AppModel` passe dans `AppModel.swift`, avec son régulateur de progression, qui lui est réservé.
- **FR-005** : un `PickWriteCoordinator` `@MainActor` prend la file d'écriture des décisions :
  - époques ;
  - travaux en attente ;
  - photo en cours ;
  - identité produite ;
  - tâche de drainage ;
  - écriture d'une photo.

  `AppModel` garde la préparation (catalogue, activation, accès en écriture, dialogues) et l'avis visible. Le coordinateur lui signale chaque fin d'écriture.
- **FR-006** : aucune propriété `private` n'est élargie pour permettre le découpage.

## Success Criteria *(mandatory)*

- **SC-001** : `MediaHubCullingApp.swift` fait moins de 200 lignes.
- **SC-002** : `AppModel` n'a plus de propriété `pick…` de file (époques, travaux, en cours, identité, tâche) ni de méthode d'écriture d'une décision.
- **SC-003** : aucun `private` d'`AppModel` n'est élargi. Le nombre de membres privés baisse, il ne monte pas.
- **SC-004** : passe complète verte ; nouvelle caractérisation (plusieurs décisions rapides) verte avant et après l'extraction.

## Hors périmètre

- Les autres responsabilités d'`AppModel` : décisions et annulation, focus de l'inspecteur, comparaison, sélection de bibliothèque. Elles relèvent de slices suivantes.
- La synchronisation de lecture (`PickSyncIndexer`), l'avis de décision et les règles `PickSyncRules` ne changent pas.
- `AppModel.swift` restera au-dessus de 800 lignes. La justification et la suite sont dans `verification.md`.
