# Tasks : Réparer deux écritures de note

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md)

## Phase 1

- [x] T001 Garder la note locale quand `recordFileWrite` enregistre un fichier restauré (`kind == .local`) dans `Sources/CullingCore/CatalogFileWrite.swift`, `CatalogRatings.swift` et `RatingSync.swift`. Une relecture du même jeton ne l’efface pas. Une relecture où seul un fichier extérieur a changé adopte toujours sa note.
- [x] T002 Couvrir T001 dans `Tests/CullingCoreTests/RatingSyncCatalogTests.swift` : restauration vers `absent` puis relecture `absent` laisse 4 ; le test d’adoption extérieure reste.
- [x] T003 Dans `Tests/CullingMediaTests/RatingWriteProbeTests.swift`, effacer un `xmp:Rating` −1 seul, refuser sans écrire le couple `xmp:Rating` −1 et `MicrosoftPhoto:Rating` −1, et faire porter le relevé ExifTool sur l’URL de l’assertion.
- [x] T004 Lancer deux fois les deux méthodes, puis `RatingSyncCatalogTests`, `RatingWriteProbeTests`, `FileWriteIntegrationTests`, `FileWriteProtectionTests`, `FileWriteCatalogTests` et `RatingMetadataReadTests`. Puis `swift build` et `swift test` une fois. Ne pas modifier `Scripts/run-app.sh` ni `Scripts/install-app.sh`. Résultat : les deux méthodes passent deux fois ; le filtre élargi (écriture, relecture, restauration, HEIC compris) passe, 74 tests, 0 échec ; `swift build` réussit ; `swift test` : 1 649 tests, 55 ignorés, 0 échec.
