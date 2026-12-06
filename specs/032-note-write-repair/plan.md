# Implementation Plan : Réparer deux écritures de note

**Branch**: `032-note-write-repair` | **Date**: 2026-12-06 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/032-note-write-repair/spec.md`

**Statut** : close le 2026-12-06, avec réserves. Aucun essai dans la fenêtre. Suite après correction : 1 649 tests, 55 ignorés, 0 échec. `swift build` réussit. Voir [verification.md](verification.md).

## Summary

Deux causes, déjà reproduites sur des fichiers temporaires et sur le commit `a5b3134`.

1. `restaurerUnePhoto` enregistre le jeton du fichier remis. `storeFileRating` voit un accord précédent « 4 étoiles » et un fichier revenu à « absent », et il adopte le fichier : `cull_rating` est supprimé. La découverte qui suit ne relit pas la note. La première vérification du test, juste après l’écriture, passe. La seconde, après restauration, lit `nil`.
2. La fixture de rejet contient `xmp:Rating` −1 et `MicrosoftPhoto:Rating` −1. `ExternalRatingRules.agrees` refuse tout pourcentage Microsoft à côté d’un rejet. Le jeton est `contradictory`, et `preparer` lève `structure` avant la relecture. `LectureExif.partagee.dernier` contient encore le relevé de `zero.jpg`. Un rejet XMP seul est déjà accepté par `preparer` (cas `.rejected`).

La correction garde la note locale lors d’un enregistrement `kind == .local`, et aligne l’essai sur la constitution : effacement d’un rejet seul, refus inchangé de la divergence Microsoft, diagnostic lu sur l’URL en échec.

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14. **Primary Dependencies** : aucune nouvelle. **Storage** : catalogue temporaire des essais, JPEG synthétiques. **Testing** : XCTest. Pas de photothèque, pas de `./Scripts/run-app.sh`, pas d’installation.

## Constitution Check

| Principe | Tenue |
|---|---|
| I Pas d’écriture implicite | La restauration et l’effacement restent des gestes déjà autorisés. Aucun sidecar. |
| II Catalogue privé | Seule la note locale déjà écrite est conservée. Décisions et collections inchangées. |
| V Note distincte de PickLabel | `digiKam:PickLabel` n’est pas lu ni écrit. Le rejet traité est `xmp:Rating`. |
| VI Essais temporaires | JPEG et catalogues créés par les tests. Les attentes ne sont pas affaiblies : la divergence Microsoft reste un refus, avec les octets comparés. |

## Design

`recordFileWrite` avec `kind == .local` passe `preserveLocal` à `storeFileRating`. Si le rapprochement voulait remplacer ou retirer la note locale, `RatingSyncRules.keepingLocalNote` la garde et pose `needsWrite` quand le fichier remis ne porte pas la même note. Une relecture suivante du même jeton reste sur `needsWrite`. `recordReadRatings`, lui, continue d’adopter un changement de fichier extérieur.

Le message d’échec de `assertVerifie` et `assertInchange` appelle ExifTool sur l’URL de l’assertion.

L’essai de rejet se scinde : `xmp:Rating` −1 seul est effacé ; `xmp:Rating` −1 plus `MicrosoftPhoto:Rating` −1 reste refusé, octets identiques.

## Structure

```text
specs/032-note-write-repair/
├── spec.md
├── plan.md
├── research.md
├── tasks.md
└── checklists/requirements.md

Sources/CullingCore/RatingSync.swift
Sources/CullingCore/CatalogRatings.swift
Sources/CullingCore/CatalogFileWrite.swift
Tests/CullingCoreTests/RatingSyncCatalogTests.swift
Tests/CullingMediaTests/RatingWriteProbeTests.swift
```
