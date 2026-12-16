# Feature Specification: Écriture des mots-clés hors d'`AppModel`

**Feature Branch**: `077-ecriture-mots-cles` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: décision de l'auteur du 2026-12-15 : poursuivre la réduction d'`AppModel.swift` (5 086 lignes après 076), en commençant par l'écriture des mots-clés dans les fichiers. La comparaison, d'abord proposée, ne pèse qu'environ 145 lignes dans `AppModel` et dépend fortement de la sélection ; elle a été écartée.

**Mesure avant** (2026-12-15) :

- `AppModel.swift` : 5 086 lignes, 101 propriétés publiées.
- L'écriture des mots-clés occupe environ 110 lignes : `scheduleKeywordFileWrite`, `resumePendingKeywordWrites` et l'ensemble privé `keywordWritesInFlight`.

**Règles de l'audit** (`docs/06-audit-complexite-et-slices.md`, F1) :

- ne pas élargir les propriétés `private` en bloc ;
- un simple déplacement en extensions ne réduit pas le couplage.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Rien ne change pour la personne (Priority: P1)

Aucun comportement, texte ou écran ne change : ajout d'un mot-clé, demande d'activation, refus, reprise des associations en attente à l'activation, désactivation en cours de passe, bilan affiché.

**Independent Test**: passe complète ; `KeywordWriteActivationTests`, `KeywordAssociationModelTests`.

**Acceptance Scenarios**:

1. **Given** l'écriture des mots-clés activée, **When** on ajoute trois mots-clés sans attendre, dont un répété, **Then** chaque mot-clé est écrit une fois et l'autre photo n'est pas touchée.
2. **Given** une cible mixte (un JPEG, un GIF refusé), **When** on ajoute un mot-clé, **Then** le bilan dit « 1 écrits, 0 en attente, 1 en échec. ».

### User Story 2 - L'écriture des mots-clés a son propre composant (Priority: P1)

L'écriture d'un mot-clé dans les fichiers (une photo après l'autre, accord relu à chaque photo, plan de réconciliation, transaction de fichier, relation enregistrée, bilan) et la reprise des associations en attente quittent `AppModel` pour un coordinateur non observé, sur le patron de `PickWriteCoordinator` (076).

**Independent Test**: lecture du code ; nombre de lignes.

## Requirements *(mandatory)*

- **FR-001** : un `KeywordWriteCoordinator` `@MainActor` prend :
  - l'ensemble des couples photo + mot-clé en cours d'écriture ;
  - l'écriture d'un mot-clé dans les fichiers d'un groupe de photos ;
  - la reprise des associations en attente d'une bibliothèque.
- **FR-002** : `AppModel` garde le sélecteur de mots-clés, l'activation, l'accès en écriture et les dialogues. Il donne au coordinateur la bibliothèque, la photo et la racine à jour, et reçoit le bilan de chaque passe pour l'avis visible (`keywordNotice`).
- **FR-003** : le code d'écriture est transféré avec ses gardes et dans le même ordre. Seul le texte du bilan est formé dans `AppModel`, qui seul connaît `AppShellText`.
- **FR-004** : aucune propriété `private` n'est élargie.

## Success Criteria *(mandatory)*

- **SC-001** : `AppModel` n'a plus `scheduleKeywordFileWrite`, `resumePendingKeywordWrites` ni `keywordWritesInFlight`.
- **SC-002** : `AppModel.swift` perd au moins 80 lignes.
- **SC-003** : aucun `private` d'`AppModel` n'est élargi ; le nombre de membres privés baisse.
- **SC-004** : passe complète verte ; nouvelle caractérisation (ajouts rapides) verte avant et après l'extraction.

## Hors périmètre

- Le sélecteur de mots-clés (état ouvert, requête, cible) et les lectures de section (`sectionKeywords`, `sectionPresences`) : les vues et 18 tests les appellent sur `AppModel`, et le gain serait faible.
- L'activation (`considerKeywordWrite`) : elle touche l'accès en écriture, les refus mémorisés et les dialogues, qui restent dans `AppModel`.
- `KeywordFileWrite`, `KeywordWriteReconcile` et le catalogue ne changent pas.
