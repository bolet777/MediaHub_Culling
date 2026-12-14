# Implementation Plan: Fluidité du défilement après une recherche Contenu

**Branch**: `057-fluidite-defilement-contenu` | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/057-fluidite-defilement-contenu/spec.md`

## Summary

Après une recherche « Contenu » stabilisée, chaque rangée de la galerie relançait la mesure SwiftUI de toute la fenêtre, parce que `ViewThatFits` reconstruisait le menu compact des actions d'état. Une seule branche reste montée. Le classement, la pagination, les filtres, l'atténuation et l'ancre de largeur restent en place.

## Technical Context

**Language/Version**: Swift 5, SwiftUI et AppKit, macOS 14

**Primary Dependencies**: `ContentSearchStatusLine`, `LayoutMarker`, `ContentSearchText` déjà présents

**Storage**: N/A

**Testing**: XCTest, `ContentSearchStatusLineLayoutTests`. La fluidité se mesure dans la vraie fenêtre Release ; un test hors écran ne la valide pas.

**Stratégie de tests** (constitution, principe VI) : un test ciblé sur l'absence de bouton surgissant et sur le choix large / étroit ; les tests de hauteur de la ligne d'état déjà là. Aucune mutation : pas de décision, d'original, de transaction, de conflit ni de migration. La passe complète n'est pas relancée pour cette correction de présentation. L'essai en fenêtre de Cyril reste distinct de la mesure.

**Target Platform**: macOS 14, fenêtre réelle

**Project Type**: application native macOS

**Performance Goals**: sur un résultat « Contenu » stabilisé, plus d'image au-delà de 32 ms à chaque rangée ; le mode « Nom » reste dans la même bande qu'avant

**Constraints**: principe III (aucun original, aucun sidecar) ; principe VII (aucun texte nouveau : le libellé « Détails ▾ » existe déjà) ; ne pas masquer le défaut en montrant moins de photos

**Scale/Scope**: la rangée d'actions de la ligne d'état. Hors périmètre : durée de la recherche, classement, nombre de résultats, vignettes, ancrage 055

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Application |
|----------|-------------|
| I | Le défaut se voit en faisant défiler un résultat « Contenu » déjà affiché |
| II | SwiftUI pour la ligne d'état, AppKit pour la grille, déjà le cas. Pas de dépendance externe |
| III | Aucune écriture dans un dossier de photos |
| IV | Aucune table, aucune donnée nouvelle |
| V | Aucune lecture externe ajoutée. Le défilement ne déclenche plus de mesure inutile de la fenêtre |
| VI | Test synthétique sur la présentation des actions. La fluidité est une mesure de fenêtre, dite à part |
| VII | Aucune clé, aucun littéral nouveau |

Aucune violation. Relecture après le dessin : le bouton étroit réutilise `ContentSearchText.StatusLine.detailsMenu` et le popover de détail existant.

## Project Structure

### Documentation (this feature)

```text
specs/057-fluidite-defilement-contenu/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/status-actions.md
├── tasks.md
└── verification.md
```

### Source Code (repository root)

```text
Sources/MediaHubCulling/ContentSearchStatusLine.swift
Tests/MediaHubCullingTests/ContentSearchStatusLineLayoutTests.swift
```

Le harnais expérimental (`ScrollFluidityBench`, sondes) a servi aux mesures avant/après, puis a été retiré du code livré.

## Complexity Tracking

Aucune exception.
