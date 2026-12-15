# Implementation Plan: Pas de XMP

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

## Technical Context

Swift 6, macOS. Cibles touchées : `CullingCore` (choix des photos à relire), `CullingMedia` (découverte, lecteur, lecture des mots-clés, écriture des mots-clés), `MediaHubCulling` (appel de la lecture). Aucune migration, aucun texte nouveau ; le bilan d'actualisation dit « une image illisible » au lieu de « un fichier illisible (image ou sidecar) ».

## Constitution Check

- III Originaux : lecture seule ; les `.xmp` ne sont plus ouverts. ✅
- IV Familles : amendement 3.1.0 ; `src_` = lectures de l'image ; `cull_` intact. ✅
- V Fil principal : inchangé ; une seule relecture des photos qui avaient un `.xmp`. ✅
- VIII Taille : des fichiers retirés ou raccourcis. ✅

## Changements

1. `LibraryDiscovery` : plus de `SidecarFile`, ni `runCollectingSidecars`, ni `DiscoveryReport.sidecars`.
2. `KeywordIndexing.run` sans `sidecarFiles` ; `KeywordIndexer.readPhoto` lit l'image seule.
3. `SidecarMatching.swift` retiré ; `SidecarObservation` et `SidecarRole` retirés de `CullingCore`.
4. `KeywordMetadataReading` : plus de `readSidecar`, `readSidecarWithPeople`, `readSidecarRating` ; `SidecarKeywordResult` retiré.
5. `Catalog.photosNeedingKeywordRead(inLibrary:retryUnreadable:)` : une photo avec une ligne `src_sidecar` est à relire.
6. `KeywordFileWrite` : plus de lecture du `.xmp` voisin ; `sidecarChanged` reste pour les codes enregistrés.
7. Constitution 3.1.0 ; `CLAUDE.md`.
8. Bilan d'actualisation : « image illisible » (fr, en).
9. Tests : les doubles d'indexeur et les tests de rattachement suivent ; tests nouveaux pour US1 et US2. Les matrices de fixtures (mots-clés F01–F22, personnes P01–P29) gardent leurs `.xmp` sur le disque, avec d'autres valeurs (« Rome », « Nice », « Lucas ») ; les valeurs attendues sont désormais dans les images. Les comptes des tests du modèle restent ceux d'avant, et l'absence des valeurs `.xmp` prouve qu'ils ne sont pas lus.

## Risques

- Perte visible de mots-clés pour 67 photos de l'auteur : voulue (décision « PAS DE XMP ») ; dite dans le rapport et dans `verification.md`.
- Relecture forcée : limitée aux photos avec une ligne `src_sidecar` (73 chez l'auteur).
