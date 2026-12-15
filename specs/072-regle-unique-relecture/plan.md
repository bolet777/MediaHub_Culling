# Implementation Plan: Règle unique de relecture

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

## Summary

Règles pures (CullingCore) : plus de conflit, note de l'image seule. Migration des conflits existants. Lecteurs (CullingMedia) : plus de note d'annexe. Écriture (MediaHubCulling) : note au clic, relecture au moment d'écrire, abandon silencieux, second essai. Retrait du code d'affichage du conflit et de la différence. Constitution 3.0.0.

## Constitution Check

- III (originaux) : aucune écriture nouvelle ; Culling écrit moins souvent (abandon). Aucun annexe lu pour la note, aucun créé.
- IV (familles) : **amendée** (exception note 2.7.0 → 3.0.0). La relecture peut remplacer une note locale en attente par une note de fichier lisible qui a changé.
- V (fil principal) : relecture de la note au moment d'écrire, dans la tâche d'écriture.
- VII : clés orphelines retirées ; aucun texte nouveau.
- VIII : `MediaHubCullingApp.swift` diminue.

## Fichiers

| Cible | Fichiers |
|---|---|
| CullingCore | `FileRating.swift`, `RatingSync.swift`, `CatalogRatings.swift` (migration), `Catalog.swift` (migrateur) |
| CullingMedia | `DisplayedMetadataRead.swift`, `KeywordIndexer.swift` |
| MediaHubCulling | `DirectFileWriteExecution.swift`, `NoteWriteCoordinator.swift`, `MediaHubCullingApp.swift`, `NoteCompactPresentation.swift`, `DecisionCommandBar.swift`, `CoreModelL10n.swift`, `Localizable.xcstrings` |
| Constitution | `.specify/memory/constitution.md` |
