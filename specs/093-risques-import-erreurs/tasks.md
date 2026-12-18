# Tasks: Course de l'import du modèle et erreurs muettes

**Input**: [spec.md](spec.md)

## Phase 1 : prise d'injection, sans changement de comportement

- [x] T001 `SemanticModelImportRunner` (FR-004) : le travail d'import sort d'`AppModel+ContentSearchModel.swift`. `AppModel.semanticModelImportRunner` vaut `.production` par défaut.

## Phase 2 : tests rouges d'abord

- [x] T002 `SemanticModelImportRaceTests`, six tests (US1 à US3) avec un import injecté libéré par le test. Rouges sur le code d'avant (voir verification.md).

## Phase 3 : code

- [x] T003 L'annulation garde la place ; seul l'import courant libère sa place et publie ses étapes et son résultat (FR-001 à FR-003).
- [x] T004 Restauration et retrait de copie refusés pendant un import, boutons désactivés (FR-005).
- [x] T005 Message d'échec de restauration et de retrait (FR-006), deux chaînes fr/en.
- [x] T006 Journal `CatalogDiagnostics` pour `upsertPhotos` (FR-007).

## Phase 4 : clôture

- [x] T007 Sabotages, passe complète.
- [x] T008 Contrôle manuel par l'auteur :
  1. Importer un modèle, l'annuler pendant la copie, relancer aussitôt « Remplacer le modèle » : rien ne démarre tant que le panneau affiche l'import ; ensuite, l'import se relance normalement.
  2. Pendant un import, « Rétablir le modèle d'origine » et « Retirer la copie » sont grisés.
  3. Après un import réussi, « Rétablir le modèle d'origine » revient au modèle embarqué.
- [x] T009 Commit local après validation.
