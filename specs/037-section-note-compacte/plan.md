# Implementation Plan: Section Note compacte

**Branch**: `037-section-note-compacte` | **Date**: 2026-12-07 | **Spec**: [spec.md](spec.md)

**Input**: [spec.md](spec.md), constitution 2.10.0, [`Maquette/droite-compact.png`](../../Maquette/droite-compact.png), inventaire `research.md`.

## Summary

La zone Note du panneau d’aperçu (une photo) devient deux lignes : titre + étoiles + menu « … », puis statut court + ⓘ. La fraction « N / 5 » et la carte cuivre volumineuse disparaissent ; les boutons d’écriture passent dans le menu. Un mapper pur choisit le statut S0–S19 et les actions A1–A9 sans toucher à `CullingCore` ni aux accords d’écriture. Les étoiles de l’inspecteur réutilisent `ThumbnailStarClick`.

Le panneau groupe garde les étoiles sans bande d’écriture fichier. Décision, sections 035, scripts et catalogue inchangés.

## Technical Context

**Language/Version**: Swift 5, macOS 14

**Primary Dependencies**: SwiftUI (`DecisionPanel`, `DecisionCommandBar`). AppKit pour la grille inchangée.

**Storage**: aucun. Journal d’écriture et sync existants.

**Testing**: XCTest. Mapper pur dans tests dédiés. Disposition fenêtre hors écran (`NoteCompactLayoutTests`). Snapshots opt-in `CULLING_NOTE_COMPACT_SNAPSHOT` (miroir slice 035).

**Stratégie de tests** (constitution VI) : ciblés sur mapper, bascule étoiles, menu ; une passe `swift test` + `swift build` en fin de slice ; pas de mutation ; quickstart et VoiceOver distincts.

**Target Platform**: macOS sandboxée existante

**Performance Goals**: le mapper est synchrone, sans I/O ; pas de rel lecture fichier au dépliage.

**Constraints**: colonne aperçu ~340 pt ; `Theme.swift`, `Scripts/*`, `/Applications` inchangés ; pas de commit dans cette phase documentaire.

**Scale/Scope**: surtout `DecisionCommandBar.swift` (+ éventuel `NoteCompactSection.swift`), tests `MediaHubCullingTests`.

## Constitution Check

| Principe | Conformité |
|---|---|
| I Trier et retrouver | Usage visible : noter et comprendre sync plus vite. |
| II Native | SwiftUI ; pas de dépendance nouvelle. |
| III Originaux intacts | Aucune règle d’écriture modifiée ; UI seulement. |
| IV Données distinctes | Note Culling vs fichier inchangée ; statuts honnêtes. |
| V Réactivité | Pas de travail lourd sur thread UI. |
| VI Essais temporaires | Synthétique + fenêtre hors écran. |

Pas de violation. Pas de tableau de complexité.

**Écart signalé** : `specs/018-star-rating/contracts/notation.md` et textes `DecisionRatingCopy.fraction` deviennent obsolètes pour l’inspecteur compact — la slice 037 l’emporte pour l’aperçu une photo ; les tests qui assertent « N / 5 » seront mis à jour en implémentation.

## Project Structure

### Documentation

```text
specs/037-section-note-compacte/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── tasks.md
├── checklists/requirements.md
├── checklists/note-compacte.md
├── contracts/statuts.md
├── contracts/actions.md
├── contracts/etoiles.md
├── contracts/presentation.md
└── captures/   # opt-in snapshot
```

### Source (implémentation future)

```text
Sources/MediaHubCulling/
├── DecisionCommandBar.swift      # refactor DecisionRatingRow compact ; FileWriteRow absorbé
├── NoteCompactPresentation.swift # mapper + types (nouveau, ou section dans DecisionCommandBar)
├── DecisionPanel.swift           # câblage présentation + menu
└── GroupActionPanel.swift        # ajustements mineurs si menu/release

Sources/CullingCore/              # inchangé
Tests/MediaHubCullingTests/
├── NoteCompactStatusTests.swift  # mapper S*, priorités
├── NoteCompactStarTests.swift    # parité ThumbnailStarClick via inspecteur
├── NoteCompactLayoutTests.swift  # 340 pt, focus
└── NoteCompactSnapshotTests.swift # opt-in
```

**Structure Decision** : mapper dans `MediaHubCulling` car purement UI ; réutiliser `ThumbnailStarClick` depuis `PhotoGrid.swift` (déplacer l’enum vers un petit fichier partagé si éviter dépendance circulaire).

## Phases d’implémentation (référence pour tasks)

1. **Fondation** : types + mapper + tests statuts priorité.
2. **US1 étoiles** : bascule + suppression fraction.
3. **US2–US3** : vue compacte + menu actions.
4. **US4** : ⓘ, focus, accessibilité.
5. **Polish** : captures, quickstart, README slice.