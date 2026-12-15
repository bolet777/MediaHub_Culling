# Implementation Plan: Retrait du stockage `.xmp`

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

## Technical Context

Swift 6, macOS, GRDB. Cibles touchées : `CullingCore` (migration, modèle, catalogue), `CullingMedia` (lecteur, extracteur, motif d'échec), `MediaHubCulling` (textes de provenance et d'avis). Migration v22. Textes retirés, aucun texte nouveau.

## Constitution Check

- III Originaux : aucune écriture ni lecture de fichier en plus. ✅
- IV Familles : seules les tables `src_` changent ; `cull_` intact (un ancien motif d'échec renommé). ✅
- V Fil principal : la migration est faite à l'ouverture du catalogue, comme les précédentes ; quelques tables `src_` recopiées. ✅
- VIII Taille : du code retiré. ✅

## Changements

1. `Catalog.removeSidecarStorage` (v22) : photos encore liées à un `.xmp` → `src_meta`, `src_keyword`, `src_tag`, `src_person`, `src_person_read` retirés ; `DROP TABLE src_sidecar` ; recréation de `src_keyword` (sans `container`), `src_person` (sans `container`), `src_tag` (sans `in_image`, `in_sidecar`), `src_file_rating` (sans `sidecar_token`, `sidecar_failed`) ; index recréés ; motifs `sidecarChanged` → `externalChange`.
2. Modèle : `KeywordContainer`, `RawKeyword.container`, `RawPerson.container`, `ConsolidatedPerson.container`, `SidecarRecord`/`SidecarNaming`/`SidecarState`, `PhotoKeywordRead.sidecars`, `KeywordNotice.sidecar…`, `PeopleNotice.sidecarUnreadable`, `KeywordSources.sidecar`/`.both`, `NoteProvenance.sidecar`, `FileRatingRead.sidecarToken`/`sidecarFailed`, `KeywordWriteFailureKind.sidecarChanged` retirés.
3. Catalogue : écritures et lectures des quatre tables suivent ; `photosNeedingKeywordRead` sans `src_sidecar`.
4. Interface : cas et textes retirés (7 clés).
5. Tests : `NoSidecarStorageMigrationTests` ; tests existants adaptés.

## Risques

- Recopie de tables : clés étrangères (`src_asset`) et index recréés ; vérifiés par `PRAGMA foreign_key_check` et les tests de catalogue.
- Migration sur un catalogue déjà relu : sans effet sur les valeurs, seules les colonnes disparaissent.
