# Tasks: Fluidité du défilement après une recherche Contenu

**Input**: Design documents from `/specs/057-fluidite-defilement-contenu/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/status-actions.md, quickstart.md

**Tests**: tests ciblés de la ligne d'état et de l'en-tête. La fluidité se juge dans la vraie fenêtre.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Mesure

- [x] T001 Mesurer, en Release dans la vraie fenêtre, le mode « Nom » et un résultat « Contenu » stabilisé sur la même bibliothèque, la même fenêtre et la même taille de vignettes, plusieurs allers-retours, avant de changer le mécanisme

## Phase 2: User Story 1 — Défiler un résultat stabilisé (P1)

**Goal**: plus d'à-coup à chaque rangée, dans les deux sens, sur un résultat « Contenu » déjà stable.

**Independent Test**: quickstart.md, puis la mesure avant/après de verification.md.

- [x] T002 [US1] Dans `Sources/MediaHubCulling/ContentSearchStatusLine.swift`, ne monter qu'une branche d'actions : boutons en ligne, ou bouton « Détails ▾ » si la largeur ne suffit pas (`data-model.md`, `contracts/status-actions.md`). Ne plus passer par `ViewThatFits` ni par un `Menu` pour ce choix
- [x] T003 [US1] Rejouer le même scénario Release. Consigner images au-delà de 32 ms et durée de flush, « Nom » et « Contenu », dans `verification.md`

## Phase 3: User Story 2 — Garder le résultat (P1)

**Goal**: pertinence, « Afficher 200 de plus », filtres, correspondances faibles, sélection et ancre 055 inchangés.

**Independent Test**: le quickstart, points 4 et 5. Le test de présentation vérifie les deux branches sans bouton surgissant.

- [x] T004 [US2] Dans `Tests/MediaHubCullingTests/ContentSearchStatusLineLayoutTests.swift`, vérifier qu'une ligne large montre `content-search-details` sans menu compact, qu'une ligne étroite montre `content-search-details-menu`, et qu'aucune des deux ne contient de bouton surgissant

## Phase 4: Essai

- [x] T005 Validation manuelle donnée par Cyril le 2026-12-14 ; détail des gestes non rapporté (voir `verification.md`)
