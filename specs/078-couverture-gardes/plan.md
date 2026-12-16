# Implementation Plan: Couvrir les deux gardes des files d'écriture

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

## Technical Context

- Swift 6, XCTest. Tests seulement : `PickWriteModelTests`, `KeywordWriteActivationTests`.
- Fichiers temporaires et catalogue temporaire ; aucune bibliothèque réelle.

## Constitution Check

- **III. Originaux** : aucune règle d'écriture ne change ; les tests écrivent dans des JPEG temporaires.
- **VI. Vérification** : chaque test est validé par un sabotage dans une copie jetable.

## Étapes

1. **T001** : `PickWriteModelTests` : observateur de fichiers aveugle, conserver puis rejeter.
2. **T002** : `KeywordWriteActivationTests` : deux passes du même mot-clé, la seconde sur a et b.
3. **T003** : trois exécutions vertes ; sabotages dans une copie ; passe complète ; `verification.md`.

## Risques

- **Ordre des tâches** (T002) : il repose sur l'ordre d'exécution du fil principal. Trois exécutions de suite le confirment.
