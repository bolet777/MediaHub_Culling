# Implementation Plan: Écriture des mots-clés hors d'`AppModel`

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

## Technical Context

- Swift 6, macOS 14 et suivants.
- Cible touchée : `MediaHubCulling` seulement. Aucun catalogue, aucune migration, aucun texte.
- Tests : `KeywordWriteActivationTests` reçoit une caractérisation. Les suites existantes restent inchangées.

## Constitution Check

- **III. Originaux** : l'écriture des mots-clés est déplacée sans changer de règle. Accord par bibliothèque relu à chaque photo, plan de réconciliation, `KeywordFileWrite` et `FileActivitySerializer` restent les mêmes. Aucun fichier annexe n'est créé.
- **V. Fil principal** : le coordinateur est `@MainActor`, comme le code d'avant ; seule l'écriture du fichier en sort.
- **VII. Localisation** : le coordinateur rend des nombres ; le texte reste formé dans `AppModel` par `AppShellText`.
- **VIII. Taille** : `AppModel` perd une responsabilité. La taille restante est justifiée dans `verification.md`.

## Étapes

1. **T001** : caractérisation dans `KeywordWriteActivationTests` : trois ajouts sans attendre, dont un répété. Elle doit passer **avant** tout déplacement.
2. **T002** : `KeywordWriteCoordinator.swift` : `write(library:photoIDs:components:pathKey:)` et `resumePending(libraryID:)`, code transféré tel quel ; plafond des littéraux mis à jour.
3. **T003** : `AppModel` délègue ; méthodes et ensemble privé retirés.
4. **T004** : tests ciblés, sabotages dans une copie, passe complète, mesures, `verification.md`.

## Risques

- **Bibliothèque relue.** Avant, chaque photo relisait `libraries` pour l'accord. Le rappel `library(id)` relit le même tableau au même moment.
- **Racine.** Avant, la racine venait de `sessions`, sinon du chemin de la bibliothèque passée. Le rappel `root(library)` reçoit cette même bibliothèque.
- **Catalogue absent.** Sans catalogue, il n'y a pas de coordinateur ; avant, l'écriture s'arrêtait sur `guard let catalog`. Même effet.
