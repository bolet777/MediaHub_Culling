# Implementation Plan: Extraire la session de rapprochement

**Branch**: `061-extraire-session-rapprochement` (répertoire documentaire ; branche git actuelle `main`) | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/061-extraire-session-rapprochement/spec.md`

## Summary

Transférer réellement d’`AppModel` à un `RelocationModel` `@MainActor` et observable l’état, les pages, les propositions, les brouillons, les recherches, la tâche et la subscription du rapprochement. `AppModel` active ou termine la session à chaque changement de bibliothèque et reçoit seulement les demandes qui concernent la découverte, l’actualisation de la bibliothèque ou le focus de la grille. Les vues de rapprochement observent directement le sous-modèle. Les règles et appels catalogue restent inchangés.

## Technical Context

**Language/Version**: Swift 5, application macOS existante

**Primary Dependencies**: SwiftUI, AppKit, Combine, `CullingCore`

**Storage**: catalogue SQLite existant via `Catalog` ; aucune table, migration ni requête métier nouvelle

**Testing**: XCTest ; suites modèle et catalogue existantes de la slice 008

**Stratégie de tests** (constitution, principe VI) : conserver les assertions métier de `RelocationModelTests`, `RelocationProposalModelTests`, `RelocationLimitsModelTests`, `RelocationCatalogTests`, `RelocationProposalRulesTests` et `RelocationLimitsCatalogTests`. Ajouter une seule caractérisation « proposition en cours puis changement réel de bibliothèque », car le test existant dont le nom mentionne ce cas ne réalise que la fermeture de feuille. Pendant le développement, exécuter les suites ciblées ; à la clôture, une compilation et une passe `full`, répétées seulement après échec ou modification. Aucune campagne de mutations : cette slice ne change ni transaction, ni algorithme, ni protection d’original. Toutes les attentes asynchrones restent bornées et les essais graphiques sont consignés à part.

**Target Platform**: macOS 14 et versions ultérieures

**Project Type**: application native macOS

**Performance Goals**: aucun gain revendiqué ; aucune requête, page ou lecture supplémentaire ; le calcul des propositions reste hors du thread d’interface

**Constraints**: comportement et messages identiques ; résultats périmés ignorés ; originaux et sidecars intacts ; aucun accès privé élargi globalement ; aucune API publique ni abstraction générique ; application compilable et utilisable après chaque étape

**Scale/Scope**: un sous-modèle, `AppModel`, `RelocationSheet`, `RelocationProposalViews`, `LibraryWindow` et les suites de rapprochement directement concernées

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- **I. Trier et retrouver avant l’analyse** : le parcours visible de rapprochement reste essayable après chaque étape ; aucune fonction d’analyse n’est ajoutée.
- **II. Application native et autonome** : le sous-modèle reste dans l’application macOS et ne crée aucune dépendance externe.
- **III. Originaux intacts** : l’extraction ne change aucun geste fichier et ajoute zéro lecture ou écriture de contenu.
- **IV. Catalogue propre et données non confondues** : le même `Catalog` et les mêmes règles de rapprochement sont utilisés ; aucune identité ni provenance ne change.
- **V. Interface réactive** : le travail de propositions reste détaché du thread d’interface ; tâche et subscription sont annulées avec la session ; une génération de session bloque les résultats périmés.
- **VI. Essais proportionnés** : une caractérisation manquante, suites ciblées, puis une passe complète et une compilation ; données exclusivement temporaires.
- **VII. Textes visibles** : aucune clé ni formulation ne change ; les vues continuent d’utiliser `L10n` et `AppLocale`.

**Gate avant recherche** : PASS. Aucune exception constitutionnelle.

**Recontrôle après conception** : PASS. Le contrat de façade ne permet que l’actualisation/bypass existants et le retour du focus ; le modèle dédié ne reçoit ni les collections, ni la sélection, ni l’état privé général d’`AppModel`.

## Project Structure

### Documentation (this feature)

```text
specs/061-extraire-session-rapprochement/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── cycle-de-vie.md
│   ├── facade-app.md
│   └── observation-vues.md
└── checklists/requirements.md
```

### Source Code (repository root)

```text
Sources/MediaHubCulling/
├── MediaHubCullingApp.swift
├── RelocationModel.swift
├── RelocationSheet.swift
├── RelocationProposalViews.swift
└── LibraryWindow.swift

Tests/MediaHubCullingTests/
├── RelocationModelTests.swift
├── RelocationProposalModelTests.swift
└── RelocationLimitsModelTests.swift

Tests/CullingCoreTests/
├── RelocationCatalogTests.swift
├── RelocationLimitsCatalogTests.swift
└── RelocationProposalRulesTests.swift
```

**Structure Decision**: ajouter un fichier applicatif dédié au propriétaire de session. Conserver les règles et le stockage dans `CullingCore`. Ne pas créer de nouveau module : la frontière recherchée est une propriété d’état et de cycle de vie, pas une API publique.

## Design et séquencement

1. **Caractériser avant déplacement** : ajouter le scénario manquant avec deux bibliothèques temporaires et une tâche de propositions retardée ou contrôlée. Il doit prouver l’absence de publication et d’écriture tardives.
2. **Introduire le propriétaire de session** : créer `RelocationModel` avec le catalogue, les états publiés, les tailles/pages, la tâche, la subscription et une génération de contexte. Déplacer les méthodes sans modifier leurs appels catalogue. `AppModel` l’active avec l’identifiant courant et le désactive avant d’installer une autre bibliothèque.
3. **Brancher la façade minimale** : `AppModel` fournit les seules opérations hors session décrites dans [contracts/facade-app.md](contracts/facade-app.md). Les sorties restent des commandes concrètes de la slice ; aucun protocole générique de coordinateur.
4. **Migrer les vues verticalement** : `RelocationSheet`, `RelocationProposalViews`, les bannières et la ligne latérale observent `RelocationModel`. `LibraryWindow` ne lit `AppModel` que pour disposer le sous-modèle et présenter la feuille.
5. **Retirer les relais transitoires** : supprimer d’`AppModel` propriétés, tâche, pages, limites, subscription et méthodes transférées. Ne garder que l’activation/désactivation, l’entrée du bilan de découverte et le traitement des effets d’application.
6. **Adapter les harnais sans affaiblir les assertions** : les suites modèle accèdent au sous-modèle pour son état propre et conservent leurs contrôles catalogue, fichiers, disposition et textes.
7. **Clôturer** : contrôles ciblés, parcours manuel court de `quickstart.md`, puis compilation et unique passe complète selon `Tests/README.md`.

À la fin de chaque étape, `swift build` ou le filtre ciblé pertinent doit réussir avant l’étape suivante. Aucun état ne doit avoir deux propriétaires durables ; les éventuels relais d’`AppModel` sont transitoires et supprimés à l’étape 5.
