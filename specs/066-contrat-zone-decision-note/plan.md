# Implementation Plan: Stabiliser le contrat de la zone décision/note

**Branch**: `066-contrat-zone-decision-note` (répertoire documentaire ; branche git `main`) | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

Créer `DecisionPanelState` (valeur immuable), `DecisionPanelActions` (fermetures groupées) et deux builders purs, `single` et `group`, dans un nouveau fichier `Sources/MediaHubCulling/DecisionPanelState.swift`. `DecisionCommandBar` reçoit `state` et `actions`. `DecisionPanel` et `GroupActionPanel` lisent les faits dans `AppModel` et appellent un builder. Le chemin non compact de la barre (ligne de stockage, `FileWriteRow`, corps groupé), inaccessible depuis les deux appelants, est retiré.

## Technical Context

**Language/Version**: Swift 5, macOS 14+

**Primary Dependencies**: SwiftUI pour les vues ; `CullingCore`, `CullingMedia` pour les règles existantes. Le fichier d'état n'importe pas SwiftUI.

**Storage**: aucun changement

**Testing**: XCTest. Nouveau `DecisionPanelStateTests` (builders purs). Suites hébergées existantes : `DecisionPresentationTests`, `DecisionCommandBronzeTests`, `DecisionAccessibilityTests`, `InspectorDecisionTests`, `InspectorRatingClickTests`, `InspectorNoteGroupTests`, `InspectorNoteMenuTests`, `InspectorNoteStatusTests`, `InspectorFocusTests`, `InspectorNoWriteTests`, `FileWriteFreshnessTests`, `InspectorTargetSizeTests`, `InspectorAccessibilityTests`, `InspectorSnapshotTests`, `InspectorHeightBudgetTests`, `InspectorLayoutTests`, `InspectorStatesTests`.

**Stratégie de tests** (principe VI) : ligne de base des suites hébergées ; builders testés purement ; suites ciblées après chaque étape ; une passe complète à la clôture. La matrice couple et la géométrie du repère actif sont déjà couvertes par `InspectorDecisionTests` (couple seul, couple suivant les règles de groupe, géométrie partagée) : la matrice est ajoutée au niveau des builders, pas dupliquée en vue.

**Constraints**: aucun changement visuel ; aucun accès élargi ; aucune API publique ; aucun texte nouveau.

**Scale/Scope**: un fichier nouveau (~150 lignes), `DecisionCommandBar.swift` (réduction), `DecisionPanel.swift`, `GroupActionPanel.swift`, un fichier de tests.

## Constitution Check

- **I.** Panneau de tri identique après chaque étape.
- **II.** SwiftUI reste la structure ; aucune logique métier déplacée dans la vue — elle en sort.
- **III.** Aucune écriture nouvelle ; les mêmes méthodes de l'application déclenchent l'écriture.
- **IV.** Note locale, note lue et état d'écriture restent distincts ; les builders reçoivent des faits déjà séparés.
- **V.** Aucun travail lourd ; builders synchrones et purs.
- **VI.** Tests purs de la matrice ; suites hébergées conservées ; une passe complète.
- **VII.** Aucun texte nouveau ; les libellés viennent des copies existantes.
- **VIII.** `DecisionCommandBar.swift` (1 381 lignes) est un hotspot : la slice retire un contrat et un chemin mort, sans abstraction nouvelle.

**Gate** : PASS.

## Project Structure

```text
specs/066-contrat-zone-decision-note/
├── spec.md, plan.md, research.md, data-model.md, quickstart.md, tasks.md
├── contracts/etat-panneau.md
└── checklists/requirements.md

Sources/MediaHubCulling/
├── DecisionPanelState.swift   (nouveau)
├── DecisionCommandBar.swift
├── DecisionPanel.swift
└── GroupActionPanel.swift

Tests/MediaHubCullingTests/
└── DecisionPanelStateTests.swift (nouveau)
```

## Design et séquencement

1. Ligne de base des suites hébergées.
2. Créer `DecisionPanelState`, `DecisionPanelActions` et les builders ; tests purs. Rien d'autre ne change : compile.
3. Brancher `DecisionCommandBar` sur `state`/`actions` et adapter les deux appelants dans le même pas (l'initialiseur change).
4. Retirer le chemin non compact et les propriétés mortes de `GroupActionPanel`.
5. Suites ciblées, compilation, passe complète, contrôle manuel.

## Complexity Tracking

Aucune violation.
