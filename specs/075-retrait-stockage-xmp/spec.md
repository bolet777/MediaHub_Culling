# Feature Specification: Retrait du stockage `.xmp`

**Feature Branch**: `075-retrait-stockage-xmp` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15 (contrôle manuel réussi)

**Input**: suite de [074](../074-pas-de-xmp/spec.md). Culling ne lit plus aucun `.xmp`. Le catalogue et le modèle gardent pourtant leur place : table `src_sidecar`, colonnes et provenances « sidecar », avis et textes. Cette slice les retire. Décision de l'auteur du 2026-12-15 : « allons-y pour la 075 ».

**Mesure avant** (2026-12-15, catalogue de l'auteur, lecture seule) : 12 lignes `src_sidecar` (photos pas encore relues depuis 074), 11 lignes `src_tag` venues d'un `.xmp`, 8 valeurs `src_keyword` d'un `.xmp`, 7 lignes `src_meta` de provenance `sidecar` ou `both`, 1 note de fichier annexe enregistrée, aucune personne ni motif d'échec « sidecar ».

**Constitution** : inchangée (3.1.0 interdit déjà toute lecture de `.xmp`).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Rien ne change pour la personne (Priority: P1)

Les mots-clés, les personnes, les notes, les filtres et les collections restent les mêmes. Aucun texte, aucun avis, aucune provenance ne parle plus de « sidecar ».

**Acceptance Scenarios**:

1. **Given** une bibliothèque lue après 074, **When** l'application s'ouvre avec 075, **Then** les mots-clés et les personnes affichés sont les mêmes.
2. **Given** une photo, **When** on regarde la provenance d'un mot-clé ou d'une personne, **Then** elle dit « image », jamais « sidecar ».

---

### User Story 2 - Une photo qui garde des valeurs `.xmp` est relue (Priority: P1)

Une photo que le catalogue rattache encore à un `.xmp` (pas encore relue depuis 074) perd ses valeurs lues à la migration et est relue à la lecture suivante de sa bibliothèque. Ses associations, décisions, notes et collections Culling ne changent pas.

**Independent Test**: `NoSidecarStorageMigrationTests`.

**Acceptance Scenarios**:

1. **Given** un catalogue d'avant 075 avec une photo rattachée à un `.xmp` et ses valeurs, **When** le catalogue est ouvert, **Then** ses valeurs lues sont retirées, elle est « à lire », et les familles `cull_` sont identiques.
2. **Given** les autres photos, **When** le catalogue est ouvert, **Then** leurs valeurs lues sont identiques.

### Edge Cases

- Un ancien motif d'échec d'écriture de mot-clé « sidecar » (`sidecarChanged`, ou la valeur française d'avant 050) devient « fichier changé » (`externalChange`).
- Une note de fichier annexe enregistrée (`src_file_rating.sidecar_token`) est retirée ; elle n'est plus lue depuis 072.
- `src_meta.source` garde sa colonne ; les valeurs `sidecar` et `both` disparaissent avec les photos relues.

## Requirements *(mandatory)*

- **FR-001** : migration `v22-no-sidecar-storage` : les valeurs lues des photos encore liées à un `.xmp` sont retirées (elles sont relues ensuite) ; `src_sidecar` est supprimée ; `src_keyword`, `src_person`, `src_tag` et `src_file_rating` sont recréées sans leurs colonnes `.xmp`.
- **FR-002** : le modèle n'a plus de conteneur (`KeywordContainer`), de rattachement (`SidecarRecord`), de provenance `sidecar`, d'avis `sidecar…`, de jeton de note annexe ni de motif `sidecarChanged`.
- **FR-003** : les textes « sidecar » du catalogue de traduction sont retirés.
- **FR-004** : les familles `cull_` et `dk_` ne changent pas ; un ancien motif « sidecar » devient `externalChange`.

## Success Criteria *(mandatory)*

- **SC-001** : aucune occurrence de `sidecar` dans `Sources`, hors l'historique des migrations (DDL v3, v6, v11) et la migration v22.
- **SC-002** : migration testée sur un catalogue d'avant 075 : valeurs `.xmp` retirées, photo à relire, `cull_` identique, `PRAGMA foreign_key_check` vide.
- **SC-003** : passe complète verte.
