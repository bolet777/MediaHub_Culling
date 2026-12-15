# Implementation Plan: Une note affichée cohérente

**Branch**: `070-note-affichee-coherente` (répertoire documentaire ; branche git `main`) | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

Trois corrections ciblées : note du JPEG pour un couple dans l'inspecteur, une seule observation du catalogue pour les cinq sources de note, écriture active prioritaire dans la ligne d'état.

## Technical Context

**Language/Version**: Swift 5, macOS 14+ ; GRDB `ValueObservation`.

**Testing**: XCTest. Nouveaux : `DecisionPanelStateTests` (couple), `NoteCompactStatusTests` (priorité), `CatalogNoteSourcesTests` (instantané), `NoteDisplayFlowTests` (modèle : écriture retenue, couple). Suites : `DecisionPanelState`, `InspectorModels`, `InspectorNote*`, `NoteCompact*`, `Rating*`, `FileWriteModel`, `NotesWriteActivation`, `CapturePair*`, `StarGrid`, `NoteFilter*`, localisation.

**Stratégie de tests** (principe VI) : tests nouveaux rouges sur l'ancien comportement visé, verts après ; suites existantes ; passe complète ; contrôle manuel sur copies.

## Constitution Check

- **I.** Comportement visible corrigé, décidé par l'auteur ; rien d'autre ne change.
- **II.** SwiftUI/AppKit inchangés.
- **III.** Aucune écriture de fichier nouvelle.
- **IV.** Familles `src_` / `cull_` lues ensemble mais jamais fusionnées.
- **V.** Observation sur le pool, publiée sur la file principale comme avant.
- **VI.** Tests d'abord, passe complète.
- **VII.** Deux clés nouvelles (fr, en).
- **VIII.** Fichier neuf pour l'observation ; `MediaHubCullingApp.swift` ne grossit pas.

**Gate** : PASS.

## Project Structure

```text
Sources/CullingCore/CatalogNoteSources.swift            (nouveau)
Sources/MediaHubCulling/MediaHubCullingApp.swift        (un abonnement au lieu de cinq)
Sources/MediaHubCulling/DecisionPanelState.swift        (note d'un couple)
Sources/MediaHubCulling/CoreModelL10n.swift             (phrase de différence)
Sources/MediaHubCulling/NoteCompactPresentation.swift   (priorité, actions)
Sources/MediaHubCulling/Resources/Localizable.xcstrings  (+ clés)
Tests/...                                               (voir Testing)
```

## Risques

| Risque | Garde |
|---|---|
| Un test fige l'ancien état « mixte » d'un couple | revue des tests qui passent `coupleIdentity` ; liste dans `verification.md` |
| Observation groupée plus coûteuse | mêmes requêtes qu'avant, une transaction au lieu de cinq ; `removeDuplicates` sur l'instantané |
| Écriture active masquant un vrai conflit | priorité limitée à l'écriture lancée par Culling ; après, la règle actuelle reprend |
