# Feature Specification: Séparer le stockage interne de `SemanticIndex`

**Feature Branch**: `068-stockage-index-semantique` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: `SemanticIndex.swift` (1 343 lignes) mêle quatre responsabilités : le schéma et ses migrations, les instructions SQL, le cycle de vie du fichier (ouverture, création, effacement, quarantaine) et le protocole de commit d'encodage (séquence, époque, liaison de source). Les séparer derrière la même façade publique. Aucun changement de schéma, de format de vecteur, de pagination ni de reprise.

**Références** : [audit de complexité](../../docs/06-audit-complexite-et-slices.md), slice 068 ; slices [041](../041-indexation-semantique-locale-persistante/spec.md) (index persistant, commit d'encodage), [042](../042-recherche-par-contenu/spec.md) (corpus paginé) ; [constitution](../../.specify/memory/constitution.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Un index qui se comporte exactement pareil (Priority: P1)

L'analyse écrit les vecteurs, la recherche par contenu les lit, l'effacement de l'index et la quarantaine d'un fichier illisible fonctionnent comme avant. Un fichier existant s'ouvre sans migration nouvelle ; un fichier d'un autre catalogue reste refusé avec la même raison.

**Why this priority**: l'index porte des heures de calcul ; une régression de format ou de refus coûterait une réanalyse complète ou laisserait des données incohérentes.

**Independent Test**: la famille `SemanticIndex*`, l'indexeur parallèle et l'annulation passent sans modification.

**Acceptance Scenarios**:

1. **Given** un index existant, **When** il est ouvert, **Then** aucune migration n'est appliquée et les vecteurs sont relus à l'identique.
2. **Given** un index d'un autre catalogue, **When** on l'ouvre, **Then** il est refusé (`catalogInstanceMismatch`).
3. **Given** un fichier illisible, **When** `openOrCreate` le rencontre, **Then** il est mis en quarantaine et un index neuf est créé.
4. **Given** un encodage capturé puis l'espace invalidé, **When** le commit arrive, **Then** il est refusé (`spaceInvalidated`) et la ligne repasse en attente.

---

### User Story 2 - Des responsabilités séparées (Priority: P1)

Le schéma (migrations, configuration, identité du fichier), les instructions SQL, le cycle de vie du fichier et le protocole de commit vivent dans des unités internes distinctes. `SemanticIndex` reste la seule surface publique.

**Why this priority**: c'est le bénéfice demandé par l'audit ; un changement de requête ne doit plus côtoyer le code de quarantaine ou de fermeture.

**Independent Test**: inventaire des déclarations publiques identique avant et après ; aucun type nouveau public.

**Acceptance Scenarios**:

1. **Given** le module `CullingCore`, **When** on liste ses déclarations publiques liées à l'index, **Then** la liste est identique à celle d'avant.
2. **Given** les nouvelles unités, **When** on les inspecte, **Then** aucune n'est publique et aucune instruction SQL n'est exposée.

---

### User Story 3 - Deux ouvertures concurrentes d'un index neuf (Priority: P2)

Deux ouvertures simultanées (par exemple l'analyse et une lecture servie) d'un index qui n'existe pas encore aboutissent toutes deux, sans migration appliquée deux fois ni refus d'un fichier « sans identité ».

**Why this priority**: `testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector` a échoué une fois pendant la passe complète de la slice 065 (`duplicate column name: encoding_session_id`) ; la cause est dans le cycle de vie que cette slice isole.

**Independent Test**: un test déterministe qui retient la première ouverture après la création du fichier et avant ses migrations.

**Acceptance Scenarios**:

1. **Given** une première ouverture retenue entre la création du fichier et ses migrations, **When** une seconde ouverture arrive, **Then** elle attend la fin de la première, puis aboutit sur le même index.
2. **Given** une mutation exclusive en cours (effacement, quarantaine), **When** une ouverture attend une création initiale, **Then** elle est refusée comme aujourd'hui (`fileMutationInProgress`).

### Edge Cases

- Fermeture concurrente (`shutDown` en parallèle) : une seule fermeture effective, un seul retrait du registre de handles.
- Échec de fermeture simulé : l'instance reste ouverte et l'erreur remonte.
- Effacement refusé : sessions d'encodage actives, chemin inattendu, identité non prouvée, autre handle ouvert.
- Ancien fichier sans identité : refusé (`legacyFileWithoutCatalogInstanceID`).
- Disque plein simulé : `diskFull` au prochain écrit.
- Erreurs SQLite : `BUSY`/`LOCKED`/`READONLY`/`IOERR` → indisponible ; `CORRUPT`/`NOTADB` → illisible.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Le schéma, les noms et l'ordre des migrations, le format des vecteurs, la pagination et les reprises NE DOIVENT PAS changer.
- **FR-002** : La surface publique de `CullingCore` (types, méthodes, propriétés, crochets d'essai publics) DOIT rester identique.
- **FR-003** : Le schéma (migrateur, configuration de base, ouverture du pool, lecture et vérification de l'identité) DOIT vivre dans une unité interne dédiée.
- **FR-004** : Les instructions SQL des lectures et écritures DOIVENT vivre dans une unité interne de stockage, appelée par `SemanticIndex` à l'intérieur de ses transactions.
- **FR-005** : L'ouverture, la création, l'effacement et la quarantaine DOIVENT vivre dans une unité interne de cycle de vie ; les méthodes statiques publiques de `SemanticIndex` la relaient.
- **FR-006** : Le protocole de commit (capture, séquence, époque, liaison, issues) DOIT rester atomique : chaque issue est décidée et écrite dans une seule transaction, comme aujourd'hui.
- **FR-007** : Refus et erreurs DOIVENT garder leur classification (`SemanticIndexError`, `SemanticIndexRefusalReason`, `SemanticEncodingCommitOutcome`).
- **FR-008** : Une ouverture ou une création DOIT attendre la fin d'une création initiale en cours sur le même fichier dans le processus, au lieu d'ouvrir un fichier dont les migrations ne sont pas terminées.
- **FR-009** : Aucun fichier source au-dessus de 500 lignes.

### Key Entities

- **SemanticIndexSchema** (interne) : migrateur, configuration, ouverture du pool, identité du fichier.
- **SemanticIndexStore** (interne) : instructions SQL sur une connexion fournie (lignes, espaces, époque, états).
- **SemanticIndexLifecycle** (interne) : ouverture, création, ouverture-ou-création, effacement, quarantaine, classification des refus.
- **SemanticIndex** (public, inchangé) : handle ouvert, fermeture unique, opérations et protocole de commit.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : 100 % des suites de `quickstart.md` passent sans modification.
- **SC-002** : L'inventaire des déclarations `public` de l'index est identique avant et après (diff vide).
- **SC-003** : `SemanticIndex.swift` passe sous 500 lignes ; aucun fichier nouveau au-dessus de 500 lignes.
- **SC-004** : Le test déterministe de FR-008 échoue sur l'ancien code et passe après.
- **SC-005** : `testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector` passe 30 fois de suite.
- **SC-006** : La passe complète réussit.

## Assumptions

- `SemanticIndexPathCoordination`, `SemanticIndexPaths`, `SemanticIndexOpenHandleRegistry` et `SemanticIndexLiveCoordination` restent tels quels, sauf l'attente de FR-008.
- La coordination entre processus n'est pas en jeu : l'application est seule à ouvrir son catalogue.
- Aucun test de modèle réel n'est nécessaire (audit).
