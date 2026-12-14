# Implementation Plan: En-tête compact et plus soigné

**Branch**: `056-entete-compact-soigne` | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/056-entete-compact-soigne/spec.md`

## Summary

Présentation seulement. Une rangée unique (pastilles, coche devant « Analyse terminée », « Détails » | « Tout effacer »). Carte pour le bandeau de correspondance faible. Style commun `ScopeBar` pour les six bandes de vue, flèche à la place de la croix. En-tête plus court sur la scène de la capture, textes du catalogue inchangés.

## Technical Context

**Language/Version**: Swift 5, SwiftUI, macOS 14

**Primary Dependencies**: application `MediaHubCulling` (`Theme`, `L10n`, `LayoutMarker`, `FlowLayout`, `QuietButtonStyle`)

**Storage**: N/A — aucun catalogue, aucune préférence nouvelle

**Testing**: XCTest, `./Scripts/test.sh fast` puis `full`. Scène de mesure : `HeaderCompactLayoutTests` (repères `library-header` et `keyword-filter-bar`)

**Stratégie de tests** (constitution, principe VI) : tests de mise en page ciblés pendant le travail ; une passe `fast` puis une passe `full` et la compilation qu'elles entraînent. Aucune mutation : pas de décision, d'original, de transaction, de conflit ni de migration. Attentes bornées (`waitUntil`, sommeil de stabilisation déjà utilisé par les scènes de mise en page). Essais graphiques listés pour Cyril, distincts des tests.

**Target Platform**: macOS 14, fenêtre minimale actuelle 1 020 × 640

**Project Type**: application native macOS

**Performance Goals**: la hauteur de l'ensemble recherche + bandeau + bande de période est strictement inférieure à l'actuelle ; pas d'objectif de débit

**Constraints**: principe VII (aucun texte visible nouveau, catalogue fr/en intact) ; icônes SF Symbol `accessibilityHidden(true)` ; libellés d'accessibilité inchangés ; marqueurs de mise en page aux mêmes noms ; pas de `.fixedSize(horizontal: false, vertical: true)` dans l'en-tête ; largeur minimale de fenêtre non augmentée

**Scale/Scope**: six bandes de vue, une rangée de filtres, un bandeau. Hors périmètre : logique de recherche, filtres, périodes, sélection, barre latérale, grille, inspecteur

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Application |
|----------|-------------|
| I | Usage visible : en-tête de la recherche « eau » et bande de période, essayable tout de suite |
| II | SwiftUI pour l'en-tête, déjà le cas. Pas de dépendance externe |
| III | Aucune écriture dans un dossier de photos |
| IV | Aucune table, aucune donnée nouvelle |
| V | Aucune lecture externe, aucun travail hors du fil d'interface |
| VI | Tests synthétiques, assertions adaptées seulement si le style change une position, intention conservée, changement consigné |
| VII | Aucune clé, aucun littéral français nouveau. Les icônes ne sont pas du texte |

Aucune violation. Relecture après le dessin : le composant partagé ne fait que présenter des chaînes déjà résolues par `L10n`.

## Project Structure

### Documentation (this feature)

```text
specs/056-entete-compact-soigne/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── presentation.md
├── tasks.md
└── verification.md          # écrit à l'implémentation (hauteurs avant/après)
```

### Source Code (repository root)

```text
Sources/MediaHubCulling/
├── ScopeBar.swift                 # nouveau : carte de vue + bouton flèche
├── ContentSearchStatusLine.swift  # rangée, coche, carte faible
├── FilterBar.swift                # FilterChips : un seul Tout effacer, alignement
├── LibraryWindow.swift            # marges de l'en-tête
├── KeywordFilterBar.swift         # barres collection et mot-clé
├── PeriodTree.swift               # PeriodBar
├── PeopleSection.swift            # PersonBar
├── ManualCollectionSection.swift  # ManualCollectionBar
├── NoteFilterSection.swift        # NoteFilterBar
└── Theme.swift                    # inchangé (couleurs déjà là)

Tests/MediaHubCullingTests/
├── HeaderCompactLayoutTests.swift # hauteur, un seul effacement, carte, barres, anglais
└── suites de mise en page existantes (assertions seulement si une position change)
```

**Structure Decision**: application unique existante. Pas de nouveau module.

## Design

1. `ScopeBar` / `ScopeExitButton` — voir [research.md](research.md) § 5 et [contracts/presentation.md](contracts/presentation.md).
2. `ContentSearchStatusLine` : paramètre pour omettre `clearContentSearch` sur la rangée nominale ; coche devant le segment « terminée » ; `weakMatchBanner` en carte `ViewThatFits`.
3. `FilterChips` : le bouton global reste le marqueur `filters-clear-all` ; filet 1 pt devant lui quand la rangée d'état est là.
4. Marges : espacement vertical de l'en-tête maintenu à 8 pt ; retirer le surplus (padding haut du bouton, bas d'en-tête, bas de barre de vue) pour que l'union des deux repères baisse. Valeurs finales notées après mesure.
5. Tests anglais : `AppLanguage.apply(.en)` puis `defer { L10n.resetForTests() }`.

## Complexity Tracking

Aucune violation de la constitution.
