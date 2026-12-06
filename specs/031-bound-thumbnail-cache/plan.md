# Implementation Plan : Borner et purger le cache de vignettes

**Branch**: `031-bound-thumbnail-cache` | **Date**: 2026-12-06 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/031-bound-thumbnail-cache/spec.md`

**Statut** : close le 2026-12-06, avec réserves. Voir [verification.md](verification.md). Mesures d’avant : [measures.md](measures.md). Mesures d’après : [measures-after.md](measures-after.md). Commit de départ `a5b313444a0a9dd8ccd701dd277f7ffedf53c276`. Le commit digiKam `a0f2ef62` n’est pas une dépendance. T017 a lancé la suite ; elle n’était pas verte.

## Summary

`ThumbnailLoader` garde ses clés, son décodage et son remplacement atomique. Il cesse de n’être borné que par 800 entrées. Un budget pur compte les octets décodés (256 Mio, refus au-dessus de 8 Mio, coût `bytesPerRow × height`) et les fichiers gérés (1 Gio, refus au-dessus de 2 Mio, dépassement temporaire de 16 Mio). Les chargeurs du même dossier partagent ce budget, la mémoire retenue et le limiteur de quatre décodages. La récence vit en mémoire et dans un index du dossier de cache, pas dans le catalogue, et un accès connu ne liste pas le dossier. La purge tourne hors du fil d’affichage, saute les entrées en cours d’usage, ne suit pas les liens, et ne supprime que des victimes prévues par [contracts/purge-vignettes.md](contracts/purge-vignettes.md).

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14. **Primary Dependencies** : ImageIO, déjà utilisées par `ThumbnailLoader`. **Aucune dépendance nouvelle.** Pas de code digiKam.

**Storage** : dossier `Caches/MediaHubCulling/thumbnails`, plus un index dans ce dossier. Catalogue SQLite **inchangé**. Aucune migration.

**Testing** : XCTest sur dossiers temporaires injectés. La comparaison d’occupation reprend le protocole de measures.md et reste hors de la suite ordinaire. Pas de photothèque, pas de cache personnel, pas de `./Scripts/run-app.sh` ni d’installation.

**Stratégie de tests** (constitution, principe VI) : tests ciblés sur le budget, l’éviction, les accès concurrents, l’interruption et les chemins. Une passe complète et une compilation à la fin de l’implémentation, pas pendant cette planification. Pas de mutation de sources. L’intégrité des fichiers extérieurs est un test sur copies temporaires.

**Target Platform** : macOS 14+, application sandboxée. **Project Type** : application de bureau.

**Performance Goals** : measures.md, section 8. Le chemin d’une clé connue ne liste pas le dossier.

**Constraints** : originaux, sidecars, catalogue et scripts de lancement intacts. Clés, annulation et rejet des résultats périmés inchangés. Pas de panneau de réglages.

**Scale/Scope** : les chargeurs d’un même dossier de vignettes. Le visualiseur plein écran et les filtres ne bougent pas.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l’analyse | **Conforme** : la grille reste le parcours. Le cache borné évite qu’un long défilement gonfle la mémoire. Aucune analyse. |
| II. Application native et autonome | **Conforme** : ImageIO déjà présent. Aucune dépendance ajoutée. |
| III. Originaux intacts | **Conforme** : la purge est refusée hors du dossier de cache résolu. Les tests d’intégrité couvrent original, sidecar, catalogue et lien. |
| IV. Catalogue propre, données non confondues | **Conforme** : aucune table. L’index de récence reste dans le dossier de cache. Une bibliothèque indisponible ne fait pas supprimer ses vignettes. |
| V. Lectures externes, interface réactive | **Conforme** : la purge est hors du fil d’affichage. Une lecture connue ne parcourt pas le dossier. L’annulation existante reste. |
| VI. Essais proportionnés sur données temporaires | **Conforme** : mesures déjà faites sur fichiers temporaires ; tests futurs de même. La comparaison lourde est sur demande. |

Re-contrôle après conception : **inchangé**. `PathGuard` est la porte du principe III. L’index hors catalogue est la porte du principe IV.

## Project Structure

### Documentation (this feature)

```text
specs/031-bound-thumbnail-cache/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── contracts/purge-vignettes.md
├── measures.md
├── quickstart.md
├── tasks.md
└── checklists/
    ├── requirements.md
    └── cache-bounds.md
```

### Source Code

```text
Sources/CullingMedia/
├── ThumbnailCacheBudget.swift    # NOUVEAU, pur : coûts, budgets, ordre de purge, PathGuard
├── ThumbnailDiskIndex.swift      # NOUVEAU : récence, adoption, index, liste unique de reprise
└── ThumbnailLoader.swift         # MODIFIÉ : budgets à la place du seul countLimit, purge hors fil

Tests/CullingMediaTests/
├── ThumbnailCacheBudgetTests.swift   # NOUVEAU
└── ThumbnailLoaderTests.swift        # MODIFIÉ ou complété : disque, concurrence, chemins
```

`PhotoItem`, `PreviewController` et `ViewerController` ne sont pas dans le périmètre, tant que leurs appels à `load` et `memoryImage` restent valides.

## Complexity Tracking

Aucune dérogation à la constitution.
